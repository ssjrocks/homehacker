---
title: Uploading without the cable
chapter: Sketches
order: 20
find: ota wifi update air makerupdates allowupdates password remote
---
An ESP32 can get its next sketch over Wi-Fi, even inside the rocket out on the pad. The sketch that is in it has to allow that.

```
#include <MakerUpdates.h>

void setup() {
  WiFi.begin("{WIFI}", "{PASSWORD}");
  allowUpdates();
}
```

- Put the two lines in, as above. The examples [web_switch](sketch:web_switch), [rocket_live](sketch:rocket_live) and [rocket_logger](sketch:rocket_logger) have them already
- Upload it once through the USB cable, then unplug the board and give it a [battery](page:battery)
- Soon the list next to Upload has the board a second time, "over Wi-Fi". Pick that and press Upload

Keep that line in every sketch you send, or the next one needs the cable again. When something goes wrong on the way, the board keeps its old sketch. `allowUpdates("secret")` makes Sketchbook ask for that password.

A Nano or Uno has no Wi-Fi and always needs the cable.
