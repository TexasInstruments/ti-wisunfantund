/******************************************************************************
 @file gpio_line.h

 @brief One GPIO line through libgpiod, for both the 1.x and the 2.x API.

 BeagleBone Black (kernel 4.19/5.x) is built against libgpiod 1.6, boards with
 a current Debian (PocketBeagle 2, kernel 6.x) against libgpiod 2.x. The build
 selects the API (GPIOD_API_V2); callers see the same functions either way.

 A line is named in one of two ways:
   - chip + line offset (recommended): the chip is "gpiochipN", a device path
     such as "/dev/gpiochip1", or the chip label printed by list-hw.sh, for
     example "600000.gpio". Labels are stable across boots, the number N of
     "gpiochipN" is not guaranteed to be.
   - legacy global number (BeagleBone Black): chip = N / 32, line = N % 32.
 *****************************************************************************/
#if !defined(GPIO_LINE_H)
#define GPIO_LINE_H

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Internal bias of an input line. Values match spi_cfg.int_bias. */
enum gpio_line_bias {
    GPIO_LINE_BIAS_AS_IS     = 0,
    GPIO_LINE_BIAS_PULL_UP   = 1,
    GPIO_LINE_BIAS_PULL_DOWN = 2,
    GPIO_LINE_BIAS_DISABLED  = 3
};

struct gpio_line_spec {
    /*! chip name, device path or chip label; NULL to use legacy_global */
    const char *chip;
    /*! line offset within chip, or -1 if unset */
    int line;
    /*! legacy global GPIO number, or -1 if unset. Used only when chip is NULL */
    int legacy_global;
};

struct gpio_line;

/*! Requests the line as an input with falling-edge events (active low INT).
 *  Returns NULL on failure, with the reason logged through the error callback. */
struct gpio_line *gpio_line_open_int(const struct gpio_line_spec *spec, const char *consumer,
                                     enum gpio_line_bias bias);

/*! Requests the line as an output with the given initial level. */
struct gpio_line *gpio_line_open_output(const struct gpio_line_spec *spec, const char *consumer,
                                        int initial_value);

/*! Level of the line, 0 or 1, or -1 on error */
int gpio_line_get(struct gpio_line *gl);

/*! Sets an output line, 0 on success */
int gpio_line_set(struct gpio_line *gl, int value);

/*! File descriptor that becomes readable on an edge, -1 if none. Not owned by the caller. */
int gpio_line_event_fd(struct gpio_line *gl);

/*! Discards queued edge events without blocking. The event fd must be non-blocking. */
void gpio_line_drain_events(struct gpio_line *gl);

/*! Human readable "gpiochip1 (601000.gpio) line 9" */
const char *gpio_line_name(const struct gpio_line *gl);

void gpio_line_close(struct gpio_line *gl);

/*! Message sink for open errors (the SPI layer routes it into its log). */
typedef void (*gpio_line_log_fn)(const char *message);
void gpio_line_set_log(gpio_line_log_fn fn);

/*! "pull-up" | "pull-down" | "disabled" | "as-is" -> bias, false if not recognised */
bool gpio_line_parse_bias(const char *text, enum gpio_line_bias *bias);

#ifdef __cplusplus
}
#endif
#endif /* GPIO_LINE_H */
