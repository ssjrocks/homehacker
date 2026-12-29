// GLASS HOUSE, the robot of the club
// This sketch drives the robot "Glass House" at the ring. It is the same kit as your "battle bot on its
// own", so the better sketch wins. Read how it fights, and write one that beats it.
// Whatever you change here is yours: the club's robot keeps the sketch it has.
//
// Its trick: it can tell a robot from a wall. While it turns, a wall comes closer bit by bit. A robot
// jumps into view: from one look to the next, something is a lot closer. So it can look further than
// others, and drives at you from the other side of the ring.
//
// Where it is weak:
//   - It only finds you while it turns. Come at it from behind
//   - It gives up after RAM milliseconds, even when it is winning
//   - Close to a wall you hardly jump into view
//   - When it backs off, it doesn't see where it goes. There is a pit

#include <MakerParts.h>
#include "wheels.h"

// ---------- SETTINGS ----------
int SEARCH = 25;      // how fast it turns while it looks around, 0 to 100
int SEES   = 150;     // whatever is further away than this doesn't count, in centimetres
int JUMP   = 15;      // so much closer from one look to the next: that is a robot
int COME   = 38;      // how fast it drives at it. Too fast, and it can't stop at the pit
int TOUCH  = 20;      // closer than this, it pushes with all it has
int RAM    = 3000;    // for so long at most, in milliseconds
int BACK   = 250;     // and then it backs off for so long
int BORED  = 2500;    // when it has found nobody for so long, it goes somewhere else

// ---------- WIRING ----------
int LEFT_PIN  = 4;    // speed controller of the left wheel, SIG
int RIGHT_PIN = 3;    // speed controller of the right wheel, SIG
int TRIG_PIN  = 6;    // distance sensor, TRIG
int ECHO_PIN  = 7;    // distance sensor, ECHO
int LEFT_EYE  = 1;    // infrared eye on the left, OUT: HIGH where it sees no floor
int RIGHT_EYE = 0;    // infrared eye on the right, OUT

int side = 1;                     // 1: it turns to the right, -1: to the left
float before = 0;                 // how far it was at the last look
unsigned long lastFound = 0;      // when it found somebody, or went somewhere else

void setup() {
  Serial.begin(115200);
  wheelsBegin(LEFT_PIN, RIGHT_PIN);
  pinMode(LEFT_EYE, INPUT_PULLDOWN);     // PULLDOWN: LOW, should its wire get torn off
  pinMode(RIGHT_EYE, INPUT_PULLDOWN);
}

void loop() {
  float now = distanceCm(TRIG_PIN, ECHO_PIN);
  bool found = now < SEES && now < before - JUMP;
  before = now;

  if (floorEnds()) {
    backOff();
  } else if (found) {
    ram();
  } else if (millis() - lastFound > BORED) {
    walk();
  } else {
    drive(SEARCH * side, -SEARCH * side);      // turn on the spot
  }
}

bool floorEnds() {
  return digitalRead(LEFT_EYE) == HIGH || digitalRead(RIGHT_EYE) == HIGH;
}

// Drives at the other robot as long as it is in view, and pushes.
void ram() {
  Serial.println("There you are!");
  unsigned long start = millis();
  while (millis() - start < RAM && !floorEnds()) {
    float now = distanceCm(TRIG_PIN, ECHO_PIN);
    if (now > SEES) {                    // it got away: look for it again
      forget();
      return;
    }
    if (now < TOUCH) drive(100, 100);
    else             drive(COME, COME);
  }
  backOff();
}

// Goes somewhere else, if there is room. From now on it turns the other way round: maybe a wall held it.
void walk() {
  Serial.println("Nobody here");
  unsigned long start = millis();
  while (millis() - start < 700 && !floorEnds() && distanceCm(TRIG_PIN, ECHO_PIN) > 40) {
    drive(COME, COME);
  }
  side = -side;
  forget();
}

// Backs off and turns a bit. Without the turn it would hang beside the pit for ever, with a wall behind it.
void backOff() {
  drive(-90, -90);
  delay(BACK);
  drive(60 * side, -60 * side);
  delay(200);
  if (floorEnds()) side = -side;         // that was the wrong way
  forget();
}

// Looks around as if for the first time.
void forget() {
  before = 0;
  lastFound = millis();
}
