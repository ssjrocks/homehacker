// The camera on the XIAO ESP32-S3 Sense.
//
//   #include <MakerCamera.h>         at the top
//   startCamera();                   in setup(). It is false when no camera answers
//   Picture p = takePicture();       p.data is a JPEG file, p.size says how many bytes it has
//
// Live on a web page:
//   addViewer(server);               in the function of the address that shows the camera
//   sendPictures();                  in loop(): everybody who watches gets the next picture
//   <img src='/camera'>              in the page, with that address
//
// In the Arduino IDE, choose Tools > PSRAM > OPI PSRAM for this board. Pictures need the extra memory.

#pragma once
#include <Arduino.h>
#include <WebServer.h>

#if !CONFIG_IDF_TARGET_ESP32S3
#error "This sketch needs a board with a camera: the XIAO ESP32-S3 Sense"
#endif
#include <esp_camera.h>

// 320 by 240 points. FRAMESIZE_VGA has 640 by 480, and takes four times as long to send.
inline bool startCamera(framesize_t size = FRAMESIZE_QVGA) {
  camera_config_t c = {};
  c.pin_xclk = 10;  c.pin_pclk = 13;  c.pin_vsync = 38; c.pin_href = 47;
  c.pin_sccb_sda = 40; c.pin_sccb_scl = 39;
  c.pin_d0 = 15; c.pin_d1 = 17; c.pin_d2 = 18; c.pin_d3 = 16; c.pin_d4 = 14; c.pin_d5 = 12; c.pin_d6 = 11; c.pin_d7 = 48;
  c.pin_pwdn = -1;  c.pin_reset = -1;
  c.xclk_freq_hz = 20000000;
  c.pixel_format = PIXFORMAT_JPEG;
  c.frame_size = size;
  c.jpeg_quality = 12;
  c.fb_count = 2;
  c.fb_location = CAMERA_FB_IN_PSRAM;
  c.grab_mode = CAMERA_GRAB_LATEST;   // always the newest one
  return esp_camera_init(&c) == ESP_OK;
}

// One picture. It gives its memory back by itself when your function ends.
struct Picture {
  camera_fb_t *frame;
  const uint8_t *data;
  size_t size;
  Picture() : frame(esp_camera_fb_get()), data(frame ? frame->buf : nullptr), size(frame ? frame->len : 0) {}
  ~Picture() { if (frame) esp_camera_fb_return(frame); }
  Picture(const Picture &) = delete;
};

inline Picture takePicture() { return Picture(); }

// ---------- live on a web page ----------
const int MAX_VIEWERS = 3;
inline NetworkClient viewers[MAX_VIEWERS];

// Keeps the line to this visitor open. A browser shows picture after picture in the same place.
inline void addViewer(WebServer &server) {
  for (NetworkClient &v : viewers) {
    if (v.connected()) continue;
    v = server.client();
    v.print("HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=picture\r\nConnection: close\r\n\r\n");
    return;
  }
  server.send(503, "text/plain", "Too many are watching already");
}

inline void sendPictures() {
  bool anybody = false;
  for (NetworkClient &v : viewers) anybody |= v.connected();
  if (!anybody) return;
  Picture p = takePicture();
  if (!p.size) return;
  for (NetworkClient &v : viewers) {
    if (!v.connected()) continue;
    v.printf("--picture\r\nContent-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n", (unsigned)p.size);
    // Somebody who doesn't take a whole picture is gone. Waiting for them again each time would stop everything else.
    if (v.write(p.data, p.size) < p.size) v.stop();
    else v.print("\r\n");
  }
}
