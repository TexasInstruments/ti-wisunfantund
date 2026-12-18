/******************************************************************************
 @file gpio_line.c

 @brief One GPIO line through libgpiod 1.x or 2.x. See gpio_line.h.
 *****************************************************************************/
#include "gpio_line.h"

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <gpiod.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct gpio_line {
    char name[112];
    int event_fd;
    struct gpiod_chip *chip;
    unsigned int offset;
#ifdef GPIOD_API_V2
    struct gpiod_line_request *request;
    struct gpiod_edge_event_buffer *events;
#else
    struct gpiod_line *line;
#endif
};

static gpio_line_log_fn gpio_log = NULL;

void gpio_line_set_log(gpio_line_log_fn fn)
{
    gpio_log = fn;
}

static void gpio_error(const char *fmt, ...)
{
    char text[256];
    va_list ap;

    va_start(ap, fmt);
    vsnprintf(text, sizeof(text), fmt, ap);
    va_end(ap);
    if (gpio_log != NULL) {
        gpio_log(text);
    } else {
        fprintf(stderr, "gpio: %s\n", text);
    }
}

bool gpio_line_parse_bias(const char *text, enum gpio_line_bias *bias)
{
    if (text == NULL || bias == NULL) {
        return false;
    }
    if (strcmp(text, "pull-up") == 0) {
        *bias = GPIO_LINE_BIAS_PULL_UP;
    } else if (strcmp(text, "pull-down") == 0) {
        *bias = GPIO_LINE_BIAS_PULL_DOWN;
    } else if (strcmp(text, "disabled") == 0) {
        *bias = GPIO_LINE_BIAS_DISABLED;
    } else if (strcmp(text, "as-is") == 0) {
        *bias = GPIO_LINE_BIAS_AS_IS;
    } else {
        return false;
    }
    return true;
}

/* ------------------------------------------------------------------ */
/* chip lookup: path, "gpiochipN", "N" or chip label                    */
/* ------------------------------------------------------------------ */
static bool all_digits(const char *s)
{
    if (*s == '\0') {
        return false;
    }
    for (; *s != '\0'; s++) {
        if (!isdigit((unsigned char)*s)) {
            return false;
        }
    }
    return true;
}

static char *chip_label_copy(struct gpiod_chip *chip)
{
#ifdef GPIOD_API_V2
    struct gpiod_chip_info *info = gpiod_chip_get_info(chip);
    char *label;

    if (info == NULL) {
        return NULL;
    }
    label = strdup(gpiod_chip_info_get_label(info));
    gpiod_chip_info_free(info);
    return label;
#else
    const char *label = gpiod_chip_label(chip);

    return (label != NULL) ? strdup(label) : NULL;
#endif
}

/* Finds the chip whose kernel label equals the text, for example "600000.gpio". */
static struct gpiod_chip *chip_open_by_label(const char *label, char *path_out, size_t path_len)
{
    DIR *dir = opendir("/dev");
    struct dirent *entry;
    struct gpiod_chip *found = NULL;

    if (dir == NULL) {
        return NULL;
    }
    while (found == NULL && (entry = readdir(dir)) != NULL) {
        char path[320];
        struct gpiod_chip *chip;
        char *chip_label;

        if (strncmp(entry->d_name, "gpiochip", 8) != 0 || !all_digits(entry->d_name + 8)) {
            continue;
        }
        snprintf(path, sizeof(path), "/dev/%s", entry->d_name);
        chip = gpiod_chip_open(path);
        if (chip == NULL) {
            continue;
        }
        chip_label = chip_label_copy(chip);
        if (chip_label != NULL && strcmp(chip_label, label) == 0) {
            found = chip;
            snprintf(path_out, path_len, "%s", path);
        } else {
            gpiod_chip_close(chip);
        }
        free(chip_label);
    }
    closedir(dir);
    return found;
}

/* True when a path has the given name as one of its directory components. */
static bool path_has_component(const char *path, const char *name)
{
    char pattern[96];
    char padded[PATH_MAX + 2];

    if (snprintf(pattern, sizeof(pattern), "/%s/", name) >= (int)sizeof(pattern)) {
        return false;
    }
    snprintf(padded, sizeof(padded), "%s/", path);
    return strstr(padded, pattern) != NULL;
}

/* Finds the chip that belongs to the platform device with the given name, for example "4804c000.gpio".
 * Some drivers (the AM335x omap GPIO driver) label their chips "gpio-32-63" by probe order, so the chip label
 * cannot identify a bank; the sysfs device path always carries the register address. */
static struct gpiod_chip *chip_open_by_device(const char *name, char *path_out, size_t path_len)
{
    DIR *dir = opendir("/dev");
    struct dirent *entry;
    struct gpiod_chip *found = NULL;

    if (dir == NULL) {
        return NULL;
    }
    while (found == NULL && (entry = readdir(dir)) != NULL) {
        char sysfs[320];
        char resolved[PATH_MAX];

        if (strncmp(entry->d_name, "gpiochip", 8) != 0 || !all_digits(entry->d_name + 8)) {
            continue;
        }
        snprintf(sysfs, sizeof(sysfs), "/sys/bus/gpio/devices/%s", entry->d_name);
        if (realpath(sysfs, resolved) != NULL && path_has_component(resolved, name)) {
            snprintf(sysfs, sizeof(sysfs), "/dev/%s", entry->d_name);
            found = gpiod_chip_open(sysfs);
            if (found != NULL) {
                snprintf(path_out, path_len, "%s", sysfs);
            }
        }
    }
    closedir(dir);
    return found;
}

static struct gpiod_chip *chip_open(const char *spec, char *path_out, size_t path_len)
{
    struct gpiod_chip *chip;

    if (spec[0] == '/') {
        snprintf(path_out, path_len, "%s", spec);
    } else if (strncmp(spec, "gpiochip", 8) == 0 && all_digits(spec + 8)) {
        snprintf(path_out, path_len, "/dev/%s", spec);
    } else if (all_digits(spec)) {
        snprintf(path_out, path_len, "/dev/gpiochip%s", spec);
    } else {
        chip = chip_open_by_label(spec, path_out, path_len);
        if (chip == NULL) {
            chip = chip_open_by_device(spec, path_out, path_len);
        }
        if (chip == NULL) {
            gpio_error("no GPIO chip with label or device name '%s' (run gpiodetect, or list-hw.sh on a PocketBeagle 2)",
                       spec);
        }
        return chip;
    }
    chip = gpiod_chip_open(path_out);
    if (chip == NULL) {
        gpio_error("cannot open %s: %s", path_out, strerror(errno));
    }
    return chip;
}

/* Fills chip/offset from the spec. Returns false with the error logged. */
static bool resolve(const struct gpio_line_spec *spec, struct gpio_line *gl, char *path, size_t path_len)
{
    char legacy_chip[32];
    const char *chip_spec;
    char *label;

    if (spec == NULL) {
        return false;
    }
    if (spec->chip != NULL && spec->chip[0] != '\0') {
        if (spec->line < 0) {
            gpio_error("GPIO chip '%s' given without a line offset", spec->chip);
            return false;
        }
        chip_spec = spec->chip;
        gl->offset = (unsigned int)spec->line;
    } else if (spec->legacy_global >= 0) {
        /* BeagleBone Black numbering: 32 lines per chip. Kernel 6.x numbers the gpiochipN nodes in probe order
         * (P9_12, GPIO1_28, was gpiochip0 line 28 on a 6.12 board, not gpiochip1), and the omap driver labels
         * chips by probe order too. The bank is therefore found by its register address in sysfs; the plain index
         * is the fallback for kernels where that is not available (4.x numbers the chips in bank order). */
        static const char *const am335x_banks[] = { "44e07000.gpio", "4804c000.gpio", "481ac000.gpio",
                                                    "481ae000.gpio" };
        const int bank = spec->legacy_global / 32;

        gl->offset = (unsigned int)(spec->legacy_global % 32);
        if (bank >= 0 && bank < (int)(sizeof(am335x_banks) / sizeof(am335x_banks[0]))) {
            gl->chip = chip_open_by_device(am335x_banks[bank], path, path_len);
            if (gl->chip != NULL) {
                goto resolved;
            }
        }
        /* Kernel 4.x labels the chips by the global range they serve, for example "gpio-32-63" for GPIO1 */
        {
            char range_label[32];

            snprintf(range_label, sizeof(range_label), "gpio-%d-%d", bank * 32, (bank * 32) + 31);
            gl->chip = chip_open_by_label(range_label, path, path_len);
            if (gl->chip != NULL) {
                goto resolved;
            }
        }
        /* Neither address nor range label found: assume probe order equals bank order */
        gpio_error("warning: no GPIO bank '%s' found in sysfs for global GPIO %d, using gpiochip%d by index "
                   "(check with gpiodetect; set int-chip/int-line if this is the wrong pin)",
                   (bank >= 0 && bank < 4) ? am335x_banks[bank] : "?", spec->legacy_global, bank);
        snprintf(legacy_chip, sizeof(legacy_chip), "gpiochip%d", bank);
        chip_spec = legacy_chip;
    } else {
        gpio_error("no GPIO configured (set a chip and line, or a global GPIO number)");
        return false;
    }
    gl->chip = chip_open(chip_spec, path, path_len);
    if (gl->chip == NULL) {
        return false;
    }
resolved:
    label = chip_label_copy(gl->chip);
    snprintf(gl->name, sizeof(gl->name), "%s (%s) line %u", path, (label != NULL) ? label : "?", gl->offset);
    free(label);
    return true;
}

static void set_nonblocking(int fd)
{
    int flags = fcntl(fd, F_GETFL);

    if (flags >= 0) {
        (void)fcntl(fd, F_SETFL, flags | O_NONBLOCK);
    }
}

#ifdef GPIOD_API_V2
/* ------------------------------------------------------------------ */
/* libgpiod 2.x                                                         */
/* ------------------------------------------------------------------ */
static enum gpiod_line_bias bias_v2(enum gpio_line_bias bias)
{
    switch (bias) {
    case GPIO_LINE_BIAS_PULL_UP:   return GPIOD_LINE_BIAS_PULL_UP;
    case GPIO_LINE_BIAS_PULL_DOWN: return GPIOD_LINE_BIAS_PULL_DOWN;
    case GPIO_LINE_BIAS_DISABLED:  return GPIOD_LINE_BIAS_DISABLED;
    default:                       return GPIOD_LINE_BIAS_AS_IS;
    }
}

static bool request_v2(struct gpio_line *gl, struct gpiod_line_settings *settings, const char *consumer)
{
    struct gpiod_line_config *lcfg = gpiod_line_config_new();
    struct gpiod_request_config *rcfg = gpiod_request_config_new();
    bool ok = false;

    if (lcfg != NULL && rcfg != NULL && settings != NULL &&
        gpiod_line_config_add_line_settings(lcfg, &gl->offset, 1, settings) == 0) {
        gpiod_request_config_set_consumer(rcfg, consumer);
        gl->request = gpiod_chip_request_lines(gl->chip, rcfg, lcfg);
        ok = (gl->request != NULL);
    }
    if (!ok) {
        gpio_error("cannot request %s: %s", gl->name, strerror(errno));
    }
    gpiod_request_config_free(rcfg);
    gpiod_line_config_free(lcfg);
    gpiod_line_settings_free(settings);
    return ok;
}

struct gpio_line *gpio_line_open_int(const struct gpio_line_spec *spec, const char *consumer,
                                     enum gpio_line_bias bias)
{
    struct gpio_line *gl = calloc(1, sizeof(*gl));
    char path[256];
    struct gpiod_line_settings *settings;

    if (gl == NULL) {
        return NULL;
    }
    gl->event_fd = -1;
    if (!resolve(spec, gl, path, sizeof(path))) {
        goto fail;
    }
    settings = gpiod_line_settings_new();
    if (settings != NULL) {
        gpiod_line_settings_set_direction(settings, GPIOD_LINE_DIRECTION_INPUT);
        gpiod_line_settings_set_edge_detection(settings, GPIOD_LINE_EDGE_FALLING);
        gpiod_line_settings_set_bias(settings, bias_v2(bias));
    }
    if (!request_v2(gl, settings, consumer)) {
        goto fail;
    }
    gl->events = gpiod_edge_event_buffer_new(16);
    gl->event_fd = gpiod_line_request_get_fd(gl->request);
    if (gl->events == NULL || gl->event_fd < 0) {
        gpio_error("no event descriptor for %s", gl->name);
        goto fail;
    }
    set_nonblocking(gl->event_fd);
    return gl;
fail:
    gpio_line_close(gl);
    return NULL;
}

struct gpio_line *gpio_line_open_output(const struct gpio_line_spec *spec, const char *consumer, int initial_value)
{
    struct gpio_line *gl = calloc(1, sizeof(*gl));
    char path[256];
    struct gpiod_line_settings *settings;

    if (gl == NULL) {
        return NULL;
    }
    gl->event_fd = -1;
    if (!resolve(spec, gl, path, sizeof(path))) {
        goto fail;
    }
    settings = gpiod_line_settings_new();
    if (settings != NULL) {
        gpiod_line_settings_set_direction(settings, GPIOD_LINE_DIRECTION_OUTPUT);
        gpiod_line_settings_set_output_value(settings, initial_value ? GPIOD_LINE_VALUE_ACTIVE
                                                                     : GPIOD_LINE_VALUE_INACTIVE);
    }
    if (!request_v2(gl, settings, consumer)) {
        goto fail;
    }
    return gl;
fail:
    gpio_line_close(gl);
    return NULL;
}

int gpio_line_get(struct gpio_line *gl)
{
    enum gpiod_line_value value = gpiod_line_request_get_value(gl->request, gl->offset);

    return (value == GPIOD_LINE_VALUE_ERROR) ? -1 : (int)value;
}

int gpio_line_set(struct gpio_line *gl, int value)
{
    return gpiod_line_request_set_value(gl->request, gl->offset,
                                        value ? GPIOD_LINE_VALUE_ACTIVE : GPIOD_LINE_VALUE_INACTIVE);
}

void gpio_line_drain_events(struct gpio_line *gl)
{
    /* wait with a zero timeout first: reading would block on an empty queue */
    while (gl->request != NULL && gl->events != NULL &&
           gpiod_line_request_wait_edge_events(gl->request, 0) == 1) {
        if (gpiod_line_request_read_edge_events(gl->request, gl->events, 16) <= 0) {
            break;
        }
    }
}

void gpio_line_close(struct gpio_line *gl)
{
    if (gl == NULL) {
        return;
    }
    if (gl->request != NULL) {
        gpiod_line_request_release(gl->request);
    }
    if (gl->events != NULL) {
        gpiod_edge_event_buffer_free(gl->events);
    }
    if (gl->chip != NULL) {
        gpiod_chip_close(gl->chip);
    }
    free(gl);
}

#else
/* ------------------------------------------------------------------ */
/* libgpiod 1.x                                                         */
/* ------------------------------------------------------------------ */
static int bias_flags_v1(enum gpio_line_bias bias)
{
#ifdef GPIOD_LINE_REQUEST_FLAG_BIAS_PULL_UP
    switch (bias) {
    case GPIO_LINE_BIAS_PULL_UP:   return GPIOD_LINE_REQUEST_FLAG_BIAS_PULL_UP;
    case GPIO_LINE_BIAS_PULL_DOWN: return GPIOD_LINE_REQUEST_FLAG_BIAS_PULL_DOWN;
    case GPIO_LINE_BIAS_DISABLED:  return GPIOD_LINE_REQUEST_FLAG_BIAS_DISABLE;
    default:                       return 0;
    }
#else
    (void)bias;
    return 0;
#endif
}

struct gpio_line *gpio_line_open_int(const struct gpio_line_spec *spec, const char *consumer,
                                     enum gpio_line_bias bias)
{
    struct gpio_line *gl = calloc(1, sizeof(*gl));
    char path[256];

    if (gl == NULL) {
        return NULL;
    }
    gl->event_fd = -1;
    if (!resolve(spec, gl, path, sizeof(path))) {
        goto fail;
    }
    gl->line = gpiod_chip_get_line(gl->chip, gl->offset);
    if (gl->line == NULL) {
        gpio_error("cannot get %s: %s", gl->name, strerror(errno));
        goto fail;
    }
    if (gpiod_line_request_falling_edge_events_flags(gl->line, consumer, bias_flags_v1(bias)) < 0) {
        gpio_error("cannot request falling edge events on %s: %s", gl->name, strerror(errno));
        goto fail;
    }
    gl->event_fd = gpiod_line_event_get_fd(gl->line);
    if (gl->event_fd < 0) {
        gpio_error("no event descriptor for %s", gl->name);
        goto fail;
    }
    set_nonblocking(gl->event_fd);
    return gl;
fail:
    gpio_line_close(gl);
    return NULL;
}

struct gpio_line *gpio_line_open_output(const struct gpio_line_spec *spec, const char *consumer, int initial_value)
{
    struct gpio_line *gl = calloc(1, sizeof(*gl));
    char path[256];

    if (gl == NULL) {
        return NULL;
    }
    gl->event_fd = -1;
    if (!resolve(spec, gl, path, sizeof(path))) {
        goto fail;
    }
    gl->line = gpiod_chip_get_line(gl->chip, gl->offset);
    if (gl->line == NULL || gpiod_line_request_output(gl->line, consumer, initial_value ? 1 : 0) < 0) {
        gpio_error("cannot request output on %s: %s", gl->name, strerror(errno));
        goto fail;
    }
    return gl;
fail:
    gpio_line_close(gl);
    return NULL;
}

int gpio_line_get(struct gpio_line *gl)
{
    return gpiod_line_get_value(gl->line);
}

int gpio_line_set(struct gpio_line *gl, int value)
{
    return gpiod_line_set_value(gl->line, value ? 1 : 0);
}

void gpio_line_drain_events(struct gpio_line *gl)
{
    struct gpiod_line_event ev;

    while (gl->event_fd >= 0 && gpiod_line_event_read_fd(gl->event_fd, &ev) == 0) {
        /* stale or already acted on */
    }
}

void gpio_line_close(struct gpio_line *gl)
{
    if (gl == NULL) {
        return;
    }
    if (gl->line != NULL) {
        gpiod_line_release(gl->line);
    }
    if (gl->chip != NULL) {
        gpiod_chip_close(gl->chip);
    }
    free(gl);
}
#endif

int gpio_line_event_fd(struct gpio_line *gl)
{
    return gl->event_fd;
}

const char *gpio_line_name(const struct gpio_line *gl)
{
    return gl->name;
}
