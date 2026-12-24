// DATA LOGGER
// Writes the temperature on an SD card, again and again.
// Every time it starts, it begins a new file: log1.csv, log2.csv and so on.
//
// Try it: let it run, and warm the thermometer with a finger. Then click the SD card
// on the board and copy its files to the computer. The Data program draws them.

#include <MakerParts.h>
#include <SD.h>

// ---------- SETTINGS ----------
int SECONDS_BETWEEN = 2;    // two seconds between measurements

// ---------- WIRING ----------
int SCK_PIN  = 4;           // the SD card
int MISO_PIN = 5;
int MOSI_PIN = 6;
int CS_PIN   = 7;
int THERMOMETER_PIN = 10;   // DS18B20, DATA pin

String fileName;

void setup() {
  Serial.begin(115200);
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  while (!SD.begin(CS_PIN)) {
    Serial.println("I can't find the SD card. Look at its wires.");
    delay(2000);
  }

  // The first name that isn't taken yet.
  int number = 1;
  while (SD.exists("/log" + String(number) + ".csv")) {
    number = number + 1;
  }
  fileName = "/log" + String(number) + ".csv";
  Serial.println("Writing to " + fileName);
  writeLine("seconds,temperature");
}

void loop() {
  float temperature = readDS18B20(THERMOMETER_PIN);
  float seconds = millis() / 1000.0;
  writeLine(String(seconds, 1) + "," + String(temperature, 2));
  Serial.println("temperature:" + String(temperature));
  delay(SECONDS_BETWEEN * 1000);
}

// Adds one line to the file. Closing it each time means that nothing is lost
// when the power goes.
void writeLine(String line) {
  File file = SD.open(fileName, FILE_APPEND);
  file.println(line);
  file.close();
}
