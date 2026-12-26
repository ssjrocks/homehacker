// ROBOT MOWER
// Mows a lawn by itself, lane by lane, and leaves the flower beds alone.
//
// 1. Put the base station on the ground and switch it on. Put the mower on the lawn and wait for a
//    long beep: now it knows where it is, to a centimetre.
// 2. Show it the lawn. Switch the transmitter on, drive to the edge, press Space, drive once around
//    and press Space again. Two beeps: got it. Then do the same around every flower bed.
// 3. Press G. It mows. You can switch the transmitter off and do something else.
//
// It never goes further out than you drove, and it still knows the lawn tomorrow. To teach it another
// lawn, drive around that one. Without a lawn G only starts the blades, and you steer.
//
// The hard parts are in motors.h, receiver.h, position.h, lawn_map.h and paper.h.

#include "motors.h"
#include "receiver.h"
#include "position.h"
#include "lawn_map.h"
#include "paper.h"

// ---------- SETTINGS ----------
int   SPEED         = 190;    // 0 to 255. In high grass the blades may need it slower
float LANE          = 0.24;   // metres from one lane to the next. The blades cut 0.30
float COMPASS_TURNS = 90;     // how far the compass is turned away from the front, in degrees

// ---------- WIRING ----------
int LEFT_1       = 4;         // motor driver, IN1
int LEFT_2       = 3;         // motor driver, IN2
int RIGHT_1      = 1;         // motor driver, IN3
int RIGHT_2      = 0;         // motor driver, IN4
int BLADE_PIN    = 2;         // mowing deck, BLADE
int STOP_PIN     = 20;        // mowing deck, STOP
int SDA_PIN      = 6;         // compass
int SCL_PIN      = 7;         // compass
int POSITION_PIN = 5;         // RTK receiver, TX
int RECEIVER_PIN = 10;        // receiver of the transmitter, IBUS
int BUZZER_PIN   = 21;

void setup() {
  Serial.begin(115200);
  motorsBegin(LEFT_1, LEFT_2, RIGHT_1, RIGHT_2);
  pinMode(BLADE_PIN, OUTPUT);
  pinMode(STOP_PIN, INPUT_PULLUP);
  receiverBegin(RECEIVER_PIN);
  positionBegin(POSITION_PIN, SDA_PIN, SCL_PIN, COMPASS_TURNS);
  loadLawn();
}

void loop() {
  lookAround();
  bool blades = switchGo && !bumped();
  if (blades && lawnKnown()) {
    mowTheLawn();
    while (switchGo) lookAround();              // wait until somebody switches it off
  } else {
    digitalWrite(BLADE_PIN, blades);
    drive((stickAhead + stickRight) * SPEED, (stickAhead - stickRight) * SPEED);
    learn();
  }
}

// Everything it feels and hears. This has to be called all the time.
void lookAround() {
  readReceiver();
  readPosition();
  static bool knew = false;
  if (exact && !knew) {
    Serial.println("Exact to a centimetre");
    beep(1, 600);
  }
  knew = exact;
}

// The deck joins STOP to ground as long as all is well. When something pushes its bumper, when it is
// lifted, or when the wire has come off, the pin goes HIGH.
bool bumped() {
  return digitalRead(STOP_PIN) == HIGH;
}

// Space on: write down the way. Space off: that was once around.
void learn() {
  static bool learning = false;
  if (switchLearn && exact) {
    if (!learning) startEdge();
    learning = true;
    addToEdge(east, north);
  } else if (learning && !switchLearn) {
    learning = false;
    beep(finishEdge() ? 2 : 5, 120);            // five short ones: that was no way around anything
  }
}

void mowTheLawn() {
  Serial.println("Mowing");
  makePaper(LANE);
  digitalWrite(BLADE_PIN, HIGH);
  // First once along every edge that it was shown, then lane after lane.
  for (int edge = 0; edge < edges; edge++) {
    if (!goTo(edgeStart(edge)) || !followEdge(edge)) return stopHere();
  }
  Place from, to;
  while (findLane(here(), from, to)) {
    if (!goTo(from) || !goTo(to)) return stopHere();
  }
  goTo(edgeStart(0));
  Serial.println("Done");
  stopHere();
  beep(3, 300);
}

void stopHere() {
  digitalWrite(BLADE_PIN, LOW);
  drive(0, 0);
}

// Goes somewhere, around whatever is in between. false when you switched it off.
bool goTo(Place goal) {
  Place next;
  while (nextStep(here(), goal, next)) {
    driveLine(here(), next);
    if (!switchGo) return false;
  }
  return switchGo;
}

bool followEdge(int edge) {
  for (int i = 0; i < edgeLength(edge); i++) {
    Place a = edgePlace(edge, i), b = edgePlace(edge, i + 1);
    if (isBlocked(a) || isBlocked(b)) continue;
    if (distance(here(), a) > 0.4 && !goTo(a)) return false;     // it had to leave something out
    driveLine(a, b);
    if (!switchGo) return false;
  }
  return true;
}

// Drives along a straight line until its end, or until something is in the way.
void driveLine(Place a, Place b) {
  float length = distance(a, b);
  float line = direction(a, b);
  while (switchGo && length > 0.02) {
    lookAround();
    if (bumped()) return backOff();
    if (!exact) {                               // no idea where it is: stand still until it knows again
      drive(0, 0);
      continue;
    }
    markMown(here());
    float ahead = distance(a, here()) * cos(radians(direction(a, here()) - line));
    float right = distance(a, here()) * sin(radians(direction(a, here()) - line));
    if (ahead > length - 0.03) return;
    // Off the line it aims back at it, at a point 30 cm further on.
    float turn = angle(line - degrees(atan(right / 0.3)) - heading);
    if (abs(turn) > 25) {                       // turn on the spot
      int spin = constrain(abs(turn) * 3, 90, 200);
      drive(turn > 0 ? spin : -spin, turn > 0 ? -spin : spin);
    } else {                                    // drive on, and slow down at the end
      float speed = SPEED * constrain((length - ahead) * 4, 0.4, 1.0);
      drive(speed + turn * 4, speed - turn * 4);
    }
  }
}

// Something is there. It goes back a little, and from now on goes around that place.
void backOff() {
  Serial.println("Bump!");
  digitalWrite(BLADE_PIN, LOW);
  markBlocked(placeAhead(0.3), 0.28);
  drive(-SPEED, -SPEED);
  for (unsigned long start = millis(); millis() - start < 600;) lookAround();
  drive(0, 0);
  while (bumped() && switchGo) lookAround();    // still? Then somebody has lifted it, or holds it
  digitalWrite(BLADE_PIN, switchGo);
}

void beep(int times, int ms) {
  for (int i = 0; i < times; i++) {
    tone(BUZZER_PIN, 1800, ms);
    delay(ms + 100);
  }
}
