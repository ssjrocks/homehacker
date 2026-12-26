## Good to know

- It is a [XIAO ESP32-S3](part:xiao_s3) with a camera on top, and has the same pins: use the names on the board, such as `D4`
- The camera needs no wires. `#include <MakerCamera.h>` has all it takes: `startCamera()`, `takePicture()`, and `addViewer(server)` with `sendPictures()` for a page
- Its own LED is on GPIO 21, and lights when the pin is LOW

How to see through it: [A board with a camera](page:live_camera).
