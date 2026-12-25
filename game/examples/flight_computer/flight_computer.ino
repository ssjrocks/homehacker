// FLIGHT COMPUTER
//
// Everything the rocket logger does, and it tells you the height live, by radio.
//
// What it does, in order:
//   1. Waits until the rocket is launched.
//   2. Writes down the flight while the rocket goes up.
//   3. Opens the parachute 2 seconds after the rocket starts to fall.
//   4. Beeps after landing, so you can find it.
//   5. Stops beeping when you pick it up. Then it is ready to fly again.
// All the time it sends its height down, ten times a second. The other board is
// "Altitude display" under Ready-made boards, and runs the sketch altitude_display.
// With its GPS it also says where it is. A scooter from the Parts Bin hears that, and its
// display points to the rocket.
//
// The red light is on while somebody hears it. Look at it before you launch.
//
// The hard parts are in rocket_tools.h (sensors, saving, Wi-Fi) and telemetry.h (the radio),
// in the same folder. You don't need those files to change how the rocket behaves.


// ---------- SETTINGS: change these and press Upload ----------

float CHUTE_DELAY  = 2.0;    // seconds between the highest point and the parachute
int   BEEP_PITCH   = 2800;   // a bigger number is a higher beep
int   BEEP_LENGTH  = 150;    // how long a beep lasts, in milliseconds (1000 = one second)
int   BEEP_EVERY   = 500;    // a new beep starts after this many milliseconds
int   HATCH_CLOSED = 20;     // where the parachute servo stands, in degrees
int   HATCH_OPEN   = 160;


// ---------- WIRING: which pin goes where ----------

int SERVO_PIN  = 4;     // parachute servo
int BUZZER_PIN = 21;    // piezo
int LED_PIN    = 20;    // red light, through a 220 ohm resistor
int GPS_PIN    = 2;     // GPS, TX pin
int SDA_PIN    = 6;     // height and motion sensors
int SCL_PIN    = 7;
int CE_PIN     = 10;    // nRF24 radio
int CSN_PIN    = 5;
int SCK_PIN    = 1;
int MISO_PIN   = 0;
int MOSI_PIN   = 3;

#include "rocket_tools.h"
#include "telemetry.h"


// ---------- THE PROGRAM ----------

// The rocket is always busy with one of these jobs:
enum Job { WAITING, GOING_UP, GOING_DOWN, PARACHUTE, BEEPING };
Job job = WAITING;

// setup() runs once, when the rocket gets power.
void setup() {
  startEverything();
  startRadio();
  moveServo(HATCH_CLOSED);
}

// loop() runs again and again, 100 times a second.
void loop() {
  readSensors();    // fills in height, highest and secondsSinceTop

  if (job == WAITING) {
    news = "ready";                           // the word that goes down with the height
    if (launched()) {
      startRecording();
      job = GOING_UP;
    }
  }

  else if (job == GOING_UP) {
    news = "up";
    if (height < highest - 1) {               // 1 metre below the top: it is falling
      job = GOING_DOWN;
    }
  }

  else if (job == GOING_DOWN) {
    news = "down";
    if (secondsSinceTop >= CHUTE_DELAY) {
      moveServo(HATCH_OPEN);
      parachuteIsOut();                       // writes the time down for the web page
      job = PARACHUTE;
    }
  }

  else if (job == PARACHUTE) {
    news = "parachute";
    if (lyingStill()) {                       // it has landed
      moveServo(HATCH_CLOSED);
      saveRecording();
      job = BEEPING;
    }
  }

  else if (job == BEEPING) {
    news = "landed";
    beep();
    if (!lyingStill()) {                      // somebody picked it up
      noTone(BUZZER_PIN);
      job = WAITING;
    }
  }
}

// Beep, pause, beep, pause...
// It looks at the clock instead of using delay(), because during a delay()
// the rocket could not feel that you pick it up.
void beep() {
  static bool sounding = false;
  bool shouldSound = millis() % BEEP_EVERY < BEEP_LENGTH;

  if (shouldSound && !sounding) tone(BUZZER_PIN, BEEP_PITCH);
  if (!shouldSound && sounding) noTone(BUZZER_PIN);
  sounding = shouldSound;
}
