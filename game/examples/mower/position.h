// Where is the mower, and where does it look? The RTK receiver says ten times a second where it is, in
// lines of text that are called NMEA. The compass says which way it is turned.
//
//   positionBegin(receiver, sda, scl, turned)   once
//   readPosition()      often. Then you know
//     east, north       metres from the place where it learned the lawn
//     exact             true when the base station helps, and it is right to a centimetre or two
//     heading           0 is north, 90 is east

#pragma once
#include <Arduino.h>
#include <MakerParts.h>
#include <Preferences.h>

struct Place { float x, y; };                 // metres east, and metres north

float east, north, heading;
bool exact = false;
double homeLat, homeLon;                      // the place that all metres are counted from
float compassTurned;
Preferences memory;                           // keeps things when the power is off

Place here() { return {east, north}; }

float distance(Place a, Place b) { return hypot(b.x - a.x, b.y - a.y); }

// Which way it is from a to b, like on a compass.
float direction(Place a, Place b) { return degrees(atan2(b.x - a.x, b.y - a.y)); }

// The same angle, from -180 to 180.
float angle(float a) {
  while (a > 180) a -= 360;
  while (a < -180) a += 360;
  return a;
}

Place placeAhead(float metres) {
  return {east + metres * sinf(radians(heading)), north + metres * cosf(radians(heading))};
}

void positionBegin(int receiver, int sda, int scl, float turned) {
  Serial1.begin(115200, SERIAL_8N1, receiver, -1);
  Wire.begin(sda, scl, 400000);
  compassTurned = turned;
  memory.begin("mower");
  homeLat = memory.getDouble("lat", 0);
  homeLon = memory.getDouble("lon", 0);
}

// 5212.3456789 means 52 degrees and 12.3456789 minutes.
double toDegrees(const char *text) {
  double v = atof(text);
  int whole = v / 100;
  return whole + (v - whole * 100) / 60;
}

// $GNGGA,120000.00,5212.0000000,N,00118.0000000,W,4,24,0.58,60.000,M,...
// After the time come the place, then a number that says how good it is. 4 is the best.
void understand(char *line) {
  if (strncmp(line, "$GNGGA", 6) != 0) return;
  char *part[8];
  for (int i = 0; i < 8; i++) {
    part[i] = strsep(&line, ",");
    if (!part[i]) return;
  }
  exact = part[6][0] == '4';
  if (!exact) return;
  double lat = toDegrees(part[2]) * (part[3][0] == 'S' ? -1 : 1);
  double lon = toDegrees(part[4]) * (part[5][0] == 'W' ? -1 : 1);
  if (homeLat == 0) {                         // the very first time: count from here
    memory.putDouble("lat", homeLat = lat);
    memory.putDouble("lon", homeLon = lon);
  }
  // One degree north is 111 km anywhere. One degree east gets shorter towards the pole.
  north = (lat - homeLat) * 111320;
  east = (lon - homeLon) * 111320 * cos(radians(homeLat));
}

void readPosition() {
  static char line[120];
  static int length = 0;
  static unsigned long heard = 0;
  while (Serial1.available()) {
    char c = Serial1.read();
    if (c == '\n') {
      line[length] = 0;
      understand(line);
      length = 0;
      heard = millis();
    } else if (length < 119) {
      line[length++] = c;
    }
  }
  if (millis() - heard > 1000) exact = false;
  float c = compassDegrees();
  if (!isnan(c)) heading = angle(c - compassTurned);
}
