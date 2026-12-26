// DRONE
// Keeps itself level and at its height, 250 times a second. The sticks only tell it where to go.
//
// Put it down flat and plug in the battery. It measures for two seconds: don't touch it.
// Then switch the transmitter on. Space starts the motors, W lets it rise.
//
// The hard parts are in sensors.h, receiver.h and motors.h.

#include "sensors.h"
#include "receiver.h"
#include "motors.h"

// ---------- SETTINGS ----------
float LEAN  = 15;    // how far it leans with the stick at its end, in degrees
float CLIMB = 1.0;   // how fast it rises and sinks, in metres a second
float TURN  = 90;    // how fast it turns, in degrees a second

// How hard it corrects. With too little it sways, with too much it trembles.
float LEAN_FIX   = 4.0;     // a degree too far: turn back with this many degrees a second
float SPIN_FIX   = 0.035;   // a degree a second too fast: change the motors by so many percent
float TURN_FIX   = 0.15;    // the same for turning left and right
float HEIGHT_FIX = 1.0;     // a metre too low: rise with this many metres a second
float CLIMB_FIX  = 12;      // a metre a second too slow: so many percent more

// ---------- WIRING ----------
int SDA_PIN = 6, SCL_PIN = 7;                      // both sensors
int RECEIVER_PIN = 10;                             // the receiver's IBUS
int FRONT_LEFT = 4, FRONT_RIGHT = 3;               // SIG of the four speed controllers
int BACK_LEFT  = 1, BACK_RIGHT  = 0;

float goal;                                        // the height it should be at
float lift, trimRight, trimNose;                   // what it has learned about itself, in percent

void setup() {
  Serial.begin(115200);
  motorsBegin(FRONT_LEFT, FRONT_RIGHT, BACK_LEFT, BACK_RIGHT);
  receiverBegin(RECEIVER_PIN);
  sensorsBegin(SDA_PIN, SCL_PIN);
}

void loop() {
  waitForNextRound();                              // 250 rounds a second
  readSensors();
  readReceiver();

  if (!switchedOn) {
    motorsOff();
    goal = height;
    lift = 30;
    trimRight = trimNose = 0;
    return;
  }

  // HEIGHT: where should it be, how fast should it get there, and how much power does that take?
  goal += stickUp * CLIMB * ROUND;
  goal = constrain(goal, height - 1, height + 1);
  float climbWanted = (goal - height) * HEIGHT_FIX + stickUp * CLIMB;
  float climbError  = climbWanted - climb;
  lift = constrain(lift + climbError * CLIMB_FIX * ROUND, 20, 80);
  float power = lift + climbError * CLIMB_FIX;

  // LEVEL: how far should it lean, how fast should it get there, and which motors have to help?
  float right = fix(stickRight * LEAN,    leanRight, spinRight, trimRight);
  float nose  = fix(-stickForward * LEAN, noseUp,    spinNose,  trimNose);
  float left  = (-stickTurn * TURN - spinLeft) * TURN_FIX;

  // To lean right, the left motors push harder. To turn left, those two push harder that turn right.
  motor(FRONT_LEFT,  power + right + nose + left);
  motor(FRONT_RIGHT, power - right + nose - left);
  motor(BACK_LEFT,   power + right - nose - left);
  motor(BACK_RIGHT,  power - right - nose + left);
}

// Percent of power that brings it from the angle it has to the one it should have.
float fix(float wanted, float angle, float spin, float &trim) {
  float spinWanted = (wanted - angle) * LEAN_FIX;
  float correction = (spinWanted - spin) * SPIN_FIX;
  trim = constrain(trim + correction * ROUND, -15, 15);   // always a little to one side? Learn it
  return correction + trim;
}
