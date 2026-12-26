// DRONE
// Keeps itself level, at its height and in its place, 250 times a second. The sticks only tell it
// where to go.
//
// Upload it while the drone stands flat next to the laptop, and don't touch it for two seconds: it
// measures. Then pull the cable, carry it outside and switch the transmitter on. Space starts the
// motors, W lets it rise, the arrows fly it.
//
// The hard parts are in sensors.h, flow.h, receiver.h and motors.h.

#include "sensors.h"
#include "flow.h"
#include "receiver.h"
#include "motors.h"

// ---------- SETTINGS ----------
float SPEED = 4;     // how fast it flies with the stick at its end, in metres a second
float CLIMB = 1.2;   // how fast it rises and sinks
float TURN  = 90;    // how fast it turns, in degrees a second
float LEAN  = 20;    // how far it may lean, in degrees

// How hard it corrects. With too little it sways, with too much it trembles.
float SPEED_FIX  = 7;       // a metre a second too slow: lean so many degrees
float WIND_FIX   = 2;       // and so many more with every second that it stays like that
float LEAN_FIX   = 4;       // a degree too far: turn back with this many degrees a second
float SPIN_FIX   = 0.035;   // a degree a second too fast: change the motors by so many percent
float TURN_FIX   = 0.15;    // the same for turning left and right
float HEIGHT_FIX = 1;       // a metre too low: rise with this many metres a second
float CLIMB_FIX  = 12;      // a metre a second too slow: so many percent more

// ---------- WIRING ----------
int SDA_PIN = 6, SCL_PIN = 7;                                  // motion sensor and barometer
int EYE_SCK = 20, EYE_MISO = 5, EYE_MOSI = 21, EYE_CS = 9;     // the eye that looks down
int RECEIVER_PIN = 10;                                         // the receiver's IBUS
int FRONT_LEFT = 4, FRONT_RIGHT = 3;                           // SIG of the four speed controllers
int BACK_LEFT  = 1, BACK_RIGHT  = 0;

// What it learns while it flies: the height to keep, the power that takes, and how it has to push
// against the wind and against its own weight, which is never quite in the middle.
float goal, lift, windRight, windForward, trimRight, trimNose;

void setup() {
  Serial.begin(115200);
  motorsBegin(FRONT_LEFT, FRONT_RIGHT, BACK_LEFT, BACK_RIGHT);
  receiverBegin(RECEIVER_PIN);
  flowBegin(EYE_SCK, EYE_MISO, EYE_MOSI, EYE_CS);
  sensorsBegin(SDA_PIN, SCL_PIN);
}

void loop() {
  waitForNextRound();                              // 250 rounds a second
  readSensors();
  readFlow();
  readReceiver();
  if (radioLost && lift < 25) switchedOn = false;  // it sinks no further, so it has landed

  if (!switchedOn) {
    motorsOff();
    thisIsTheGround();
    goal = 0;
    lift = 30;
    windRight = windForward = trimRight = trimNose = 0;
    return;
  }

  // PLACE: how fast should it fly, and how far does it have to lean for that?
  float leanWanted = lean(stickRight * SPEED - speedRight, windRight);
  float diveWanted = lean(stickForward * SPEED - speedForward, windForward);

  // HEIGHT: how fast should it rise, and how much power does that take?
  goal += stickUp * CLIMB * ROUND;
  goal = constrain(goal, height - 1, height + 1);
  float climbError = (goal - height) * HEIGHT_FIX + stickUp * CLIMB - climb;
  lift = constrain(lift + climbError * CLIMB_FIX * ROUND, 20, 80);
  float power = lift + climbError * CLIMB_FIX;

  // LEVEL: which motors have to help so that it leans as it should?
  float right = level(leanWanted - leanRight, spinRight, trimRight);
  float nose  = level(-diveWanted - noseUp, spinNose, trimNose);
  float left  = (-stickTurn * TURN - spinLeft) * TURN_FIX;

  // To lean right, the left motors push harder. To turn left, those two push harder that turn right.
  motor(FRONT_LEFT,  power + right + nose + left);
  motor(FRONT_RIGHT, power - right + nose - left);
  motor(BACK_LEFT,   power + right - nose - left);
  motor(BACK_RIGHT,  power - right - nose + left);
}

// Degrees to lean when it is so many metres a second too slow.
float lean(float tooSlow, float &wind) {
  wind = seesGround ? constrain(wind + tooSlow * WIND_FIX * ROUND, -LEAN, LEAN) : 0;
  return constrain(tooSlow * SPEED_FIX + wind, -LEAN, LEAN);
}

// Percent of power that brings it to the angle it should have.
float level(float degreesOff, float spin, float &trim) {
  float correction = (degreesOff * LEAN_FIX - spin) * SPIN_FIX;
  trim = constrain(trim + correction * ROUND, -15, 15);
  return correction + trim;
}
