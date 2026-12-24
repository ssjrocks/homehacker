// Espressif's own driver for the display's bigger brother, with the chip's SPI block doing the work.
#include <driver/spi_master.h>
#include <esp_lcd_panel_io.h>
#include <esp_lcd_panel_ops.h>
#include <esp_lcd_panel_vendor.h>

const int CLK = 4, OUT = 6, CS = 7, DC = 3, RES = 10;

void setup() {
  Serial.begin(115200);
  spi_bus_config_t bus = {};
  bus.sclk_io_num = CLK;
  bus.mosi_io_num = OUT;
  bus.miso_io_num = bus.quadwp_io_num = bus.quadhd_io_num = -1;
  bus.max_transfer_sz = 128 * 40 * 2;
  Serial.println(esp_err_to_name(spi_bus_initialize(SPI2_HOST, &bus, SPI_DMA_CH_AUTO)));
  esp_lcd_panel_io_spi_config_t io = {};
  io.cs_gpio_num = (gpio_num_t)CS;
  io.dc_gpio_num = (gpio_num_t)DC;
  io.pclk_hz = 20000000;
  io.trans_queue_depth = 4;
  io.lcd_cmd_bits = io.lcd_param_bits = 8;
  esp_lcd_panel_io_handle_t wire;
  Serial.println(esp_err_to_name(esp_lcd_new_panel_io_spi((esp_lcd_spi_bus_handle_t)SPI2_HOST, &io, &wire)));
  esp_lcd_panel_dev_config_t dev = {};
  dev.reset_gpio_num = (gpio_num_t)RES;
  dev.rgb_ele_order = LCD_RGB_ELEMENT_ORDER_RGB;
  dev.bits_per_pixel = 16;
  esp_lcd_panel_handle_t panel;
  Serial.println(esp_err_to_name(esp_lcd_new_panel_st7789(wire, &dev, &panel)));
  esp_lcd_panel_reset(panel);
  esp_lcd_panel_init(panel);
  esp_lcd_panel_mirror(panel, true, true);
  esp_lcd_panel_disp_on_off(panel, true);
  static uint16_t part[128 * 40];
  for (int y = 0; y < 160; y += 40) {
    for (int i = 0; i < 128 * 40; i++) {
      uint16_t c = (i % 128) >> 2 << 11 | y / 40 * 16;
      part[i] = c >> 8 | c << 8;
    }
    esp_lcd_panel_draw_bitmap(panel, 0, y, 128, y + 40, part);
    delay(30);
  }
  Serial.println("done");
}

void loop() {
  delay(10);
}
