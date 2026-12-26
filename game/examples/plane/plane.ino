// PLANE WITH AN AUTOPILOT
// The stick says how far the plane should lean and how high its nose should point. Let go of it, and
// the plane flies level again. Space switches the autopilot on: it circles at the height it has, all
// by itself. It does the same when it can't hear the transmitter any more.
//
// Upload it while the plane stands next to the laptop, and don't touch it for two seconds: it
// measures. Then pull the cable and carry it to the gravel track.
//
// The hard parts are in sensors.h, receiver.h and controls.h.

#include "sensors.h"
#include "receiver.h"
#include "controls.h"

// ---------- SETTINGS ----------
float LEAN   = 45;    // how far it leans with the stick at its end, in degrees
float NOSE   = 25;    // how far the nose goes up or down
float CIRCLE = 25;    // how far the autopilot leans to fly its circles
float CRUISE = 72;    // power that keeps it at its height, in percent
float LOWEST = 12;    // the autopilot climbs at least this high, in metres

// How hard it corrects. With too little it sways, with too much it trembles.
float LEAN_FIX   = 2.5;   // a degree too far: move the flaps by so many percent
float NOSE_FIX   = 3;     // the same for the nose
float SPIN_FIX   = 0.3;   // a degree a second too fast: slow it down with so many percent
float HEIGHT_FIX = 3;     // a metre too low: lift the nose by so many degrees
float POWER_FIX  = 8;     // and give so many percent more power

// ---------- WIRING ----------
int SDA_PIN = 6, SCL_PIN = 7;      // motion sensor and barometer
int RECEIVER_PIN = 10;             // the receiver's IBUS
int MOTOR_PIN = 4;                 // SIG of the speed controller
int ROLL_PIN = 3, NOSE_PIN = 1, RUDDER_PIN = 0;   // SIG of the three servos

float goal;               // the height that the autopilot keeps
bool autopilot = false;

void setup() {
  Serial.begin(115200);
  controlsBegin(MOTOR_PIN, ROLL_PIN, NOSE_PIN, RUDDER_PIN);
  receiverBegin(RECEIVER_PIN);
  sensorsBegin(SDA_PIN, SCL_PIN);
}

void loop() {
  waitForNextRound();                          // 250 rounds a second
  readSensors();
  readReceiver();

  // Only up in the air, or it would drive off without you.
  bool wanted = (switchedOn || radioLost) && height > (autopilot ? 1 : 3);
  if (wanted && !autopilot) goal = max(height, LOWEST);
  autopilot = wanted;

  float leanWanted = stickRight * LEAN;
  float noseWanted = stickPull * NOSE;
  float power      = stickPower * 50 + 50;
  if (autopilot) {
    float tooLow = goal - height;
    leanWanted = CIRCLE;
    noseWanted = constrain(tooLow * HEIGHT_FIX - climb * 4, -12, 15);
    power      = constrain(CRUISE + tooLow * POWER_FIX, 30, 100);
  }
  if (power < 2 && height < 1) thisIsTheGround();

  motor(power);
  roll((leanWanted - leanRight) * LEAN_FIX - spinRight * SPIN_FIX);
  nose((noseWanted - noseUp) * NOSE_FIX - spinNose * SPIN_FIX + abs(leanRight) * 0.6);   // a turn needs a little pull
  rudder(stickRudder * 100 + leanRight * 0.5);
}
