// A small flat interface over simavr for the Rust side: one ATmega328P with its pins, ADC, serial
// port and I2C master.
#include <stdlib.h>
#include <string.h>
#include "sim_avr.h"
#include "sim_elf.h"
#include "avr_ioport.h"
#include "avr_adc.h"
#include "avr_uart.h"
#include "avr_twi.h"
#include "avr_spi.h"
#include "avr_eeprom.h"

#define PINS 24 // B0-7, C0-7, D0-7
#define LOG 8192

typedef struct pin_t {
	uint8_t level;
	uint64_t since;       // cycle of the last edge
	uint64_t high;        // cycles spent high in this quantum
	uint64_t last_rise;
	uint64_t pulse, period; // the last complete high pulse, and rise-to-rise time
	uint64_t last_edge;
} pin_t;

// Returns: for a start or write, nonzero if a device acknowledged; for a read, the byte.
typedef int (*i2c_cb)(void *user, int op, uint8_t addr, uint8_t data);
typedef void (*uart_cb)(void *user, uint8_t byte);
// Returns the byte that came back at the same time.
typedef int (*spi_cb)(void *user, uint8_t byte);

struct shim_t;
typedef struct pin_ref_t { struct shim_t *s; int i; } pin_ref_t;

typedef struct shim_t {
	avr_t *avr;
	pin_t pin[PINS];
	pin_ref_t refs[PINS];
	uint64_t quantum_start;
	avr_irq_t *twi_in, *uart_in, *spi_in;
	int xon;
	uint32_t log_pins;    // pins whose every edge is kept, for LED strips and the oscilloscope
	uint32_t logged;
	uint64_t log[LOG];    // cycle << 7 | pin << 2 | the chip drives it << 1 | level
	void *user;
	i2c_cb i2c;
	uart_cb uart;
	spi_cb spi;
} shim_t;

// Only sim_elf.c and sim_hex.c would provide this, and we load firmware ourselves.
int elf_read_firmware(const char *file, elf_firmware_t *firmware) { return -1; }

static void quiet(avr_t *avr, const int level, const char *fmt, va_list ap) {}
static void no_sleep(avr_t *avr, avr_cycle_count_t n) {}

static void on_pin(struct avr_irq_t *irq, uint32_t value, void *param) {
	pin_ref_t *r = param;
	pin_t *p = &r->s->pin[r->i];
	uint64_t now = r->s->avr->cycle;
	uint8_t v = value & 1;
	if (v == p->level) return;
	if ((r->s->log_pins >> r->i & 1) && r->s->logged < LOG) {
		avr_ioport_state_t st;
		memset(&st, 0, sizeof(st));
		avr_ioctl(r->s->avr, AVR_IOCTL_IOPORT_GETSTATE('B' + r->i / 8), &st);
		int out = st.ddr >> (r->i % 8) & 1;
		r->s->log[r->s->logged++] = now << 7 | r->i << 2 | out << 1 | v;
	}
	if (p->level) {
		p->high += now - p->since;
		p->pulse = now - p->last_rise;
	} else {
		p->period = p->last_rise ? now - p->last_rise : 0;
		p->last_rise = now;
	}
	p->level = v;
	p->since = now;
	p->last_edge = now;
}

static void on_uart(struct avr_irq_t *irq, uint32_t value, void *param) {
	shim_t *s = param;
	s->uart(s->user, (uint8_t)value);
}
static void on_xon(struct avr_irq_t *irq, uint32_t value, void *param) { ((shim_t *)param)->xon = 1; }
static void on_xoff(struct avr_irq_t *irq, uint32_t value, void *param) { ((shim_t *)param)->xon = 0; }

static void on_spi(struct avr_irq_t *irq, uint32_t value, void *param) {
	shim_t *s = param;
	avr_raise_irq(s->spi_in, s->spi(s->user, (uint8_t)value));
}

static void on_twi(struct avr_irq_t *irq, uint32_t value, void *param) {
	shim_t *s = param;
	avr_twi_msg_irq_t v;
	v.u.v = value;
	uint8_t addr = v.u.twi.addr;
	if (v.u.twi.msg & TWI_COND_STOP) s->i2c(s->user, 3, addr >> 1, 0);
	if (v.u.twi.msg & TWI_COND_START) {
		if (s->i2c(s->user, (addr & 1) ? 1 : 0, addr >> 1, 0))
			avr_raise_irq(s->twi_in, avr_twi_irq_msg(TWI_COND_ACK, addr, 1));
	}
	if (v.u.twi.msg & TWI_COND_WRITE) {
		if (s->i2c(s->user, 2, addr >> 1, v.u.twi.data))
			avr_raise_irq(s->twi_in, avr_twi_irq_msg(TWI_COND_ACK, addr, 1));
	}
	if (v.u.twi.msg & TWI_COND_READ) {
		int b = s->i2c(s->user, 4, addr >> 1, 0);
		avr_raise_irq(s->twi_in, avr_twi_irq_msg(TWI_COND_READ, addr, (uint8_t)b));
	}
}

shim_t *hh_avr_new(uint32_t hz, void *user, i2c_cb i2c, uart_cb uart, spi_cb spi) {
	avr_global_logger_set(quiet);
	avr_t *avr = avr_make_mcu_by_name("atmega328p");
	if (!avr) return NULL;
	shim_t *s = calloc(1, sizeof(*s));
	s->avr = avr;
	s->user = user;
	s->i2c = i2c;
	s->uart = uart;
	s->spi = spi;
	s->xon = 1;
	avr_init(avr);
	avr->frequency = hz;
	avr->vcc = avr->avcc = avr->aref = 5000;
	avr->sleep = no_sleep;
	avr->log = 0;
	pin_ref_t *refs = s->refs;
	for (int i = 0; i < PINS; i++) {
		refs[i].s = s;
		refs[i].i = i;
		avr_irq_t *irq = avr_io_getirq(avr, AVR_IOCTL_IOPORT_GETIRQ('B' + i / 8), i % 8);
		if (irq) avr_irq_register_notify(irq, on_pin, &refs[i]);
	}
	uint32_t flags = 0;
	avr_ioctl(avr, AVR_IOCTL_UART_GET_FLAGS('0'), &flags);
	flags &= ~(AVR_UART_FLAG_STDIO | AVR_UART_FLAG_POOL_SLEEP);
	avr_ioctl(avr, AVR_IOCTL_UART_SET_FLAGS('0'), &flags);
	avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_OUTPUT), on_uart, s);
	avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_OUT_XON), on_xon, s);
	avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_OUT_XOFF), on_xoff, s);
	s->uart_in = avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_INPUT);
	s->twi_in = avr_io_getirq(avr, AVR_IOCTL_TWI_GETIRQ(0), TWI_IRQ_INPUT);
	avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_TWI_GETIRQ(0), TWI_IRQ_OUTPUT), on_twi, s);
	s->spi_in = avr_io_getirq(avr, AVR_IOCTL_SPI_GETIRQ(0), SPI_IRQ_INPUT);
	avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_SPI_GETIRQ(0), SPI_IRQ_OUTPUT), on_spi, s);
	return s;
}

void hh_avr_free(shim_t *s) {
	avr_terminate(s->avr);
	free(s->avr);
	free(s);
}

void hh_avr_load(shim_t *s, const uint8_t *code, uint32_t len, uint32_t addr) {
	if (addr + len > s->avr->flashend + 1) return;
	memcpy(s->avr->flash + addr, code, len);
	if (addr + len > s->avr->codeend) s->avr->codeend = s->avr->flashend;
}

void hh_avr_erase(shim_t *s) { memset(s->avr->flash, 0xff, s->avr->flashend + 1); }

void hh_avr_reset(shim_t *s) {
	avr_reset(s->avr);
	s->xon = 1;
}

// Starts counting how long each pin is high.
void hh_avr_begin(shim_t *s) {
	s->quantum_start = s->avr->cycle;
	for (int i = 0; i < PINS; i++) {
		s->pin[i].high = 0;
		if (s->pin[i].level) s->pin[i].since = s->avr->cycle;
	}
}

void hh_avr_log(shim_t *s, uint32_t pins) { s->log_pins = pins; }

// Hands over the logged edges and empties the log.
uint32_t hh_avr_take_log(shim_t *s, uint64_t *out) {
	uint32_t n = s->logged;
	memcpy(out, s->log, n * sizeof(*out));
	s->logged = 0;
	return n;
}

// Runs to an absolute cycle count. Returns 0 while the chip is alive.
int hh_avr_run_until(shim_t *s, uint64_t cycle) {
	while (s->avr->cycle < cycle) {
		int st = avr_run(s->avr);
		if (st == cpu_Done || st == cpu_Crashed) return st;
	}
	return 0;
}

int hh_avr_level(shim_t *s, int i) { return s->pin[i].level; }

uint64_t hh_avr_cycle(shim_t *s) { return s->avr->cycle; }

// ddr, port, level and timing of one pin (0-7 port B, 8-15 port C, 16-23 port D) over the last run.
void hh_avr_pin(shim_t *s, int i, int *ddr, int *port, int *level, uint64_t *high, uint64_t *span,
		uint64_t *pulse, uint64_t *period, uint64_t *quiet_for) {
	avr_ioport_state_t st;
	memset(&st, 0, sizeof(st));
	avr_ioctl(s->avr, AVR_IOCTL_IOPORT_GETSTATE('B' + i / 8), &st);
	pin_t *p = &s->pin[i];
	uint64_t now = s->avr->cycle;
	*ddr = (st.ddr >> (i % 8)) & 1;
	*port = (st.port >> (i % 8)) & 1;
	*level = p->level;
	*high = p->high + (p->level ? now - p->since : 0);
	*span = now - s->quantum_start;
	*pulse = p->pulse;
	*period = p->period;
	*quiet_for = now - p->last_edge;
}

void hh_avr_drive(shim_t *s, int i, int level) {
	avr_irq_t *irq = avr_io_getirq(s->avr, AVR_IOCTL_IOPORT_GETIRQ('B' + i / 8), i % 8);
	if (irq) avr_raise_irq(irq, level);
}

void hh_avr_adc(shim_t *s, int ch, uint32_t mv) {
	avr_raise_irq(avr_io_getirq(s->avr, AVR_IOCTL_ADC_GETIRQ, ADC_IRQ_ADC0 + ch), mv);
}

void hh_avr_supply(shim_t *s, uint32_t mv) { s->avr->vcc = s->avr->avcc = s->avr->aref = mv; }

// Returns 0 when the receive buffer is full; try again later.
int hh_avr_uart_in(shim_t *s, uint8_t b) {
	if (!s->xon) return 0;
	avr_raise_irq(s->uart_in, b);
	return 1;
}
