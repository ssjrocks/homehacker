// Two boards with this sketch talk to each other over an nRF24 and over LoRa. The one that gets an
// "a" on its serial port asks, the other one answers.
#include <MakerNrf.h>
#include <MakerLora.h>

#if defined(CONFIG_IDF_TARGET_ESP32C3) || defined(CONFIG_IDF_TARGET_ESP32C6) || defined(CONFIG_IDF_TARGET_ESP32S3)
const int CLK = 4, IN = 5, OUT = 6, CE = 3, CSN = 7, CS = 1, RST = 10;
#elif defined(ESP32)
const int CLK = 18, IN = 19, OUT = 23, CE = 4, CSN = 5, CS = 14, RST = 13;
#else
const int CE = 9, CSN = 10, CS = 8, RST = 7;
#endif

bool asks = false;
int n = 0;
unsigned long next = 0;

void setup() {
  Serial.begin(115200);
#ifdef ESP32
  SPI.begin(CLK, IN, OUT);
#else
  SPI.begin();
#endif
  pinMode(CS, OUTPUT);
  digitalWrite(CS, HIGH);
  bool a = nrfBegin(CE, CSN), b = loraBegin(CS, RST);
  Serial.print("modules ");
  Serial.print(a);
  Serial.println(b);
}

void loop() {
  if (Serial.read() == 'a') asks = true;
  if (asks && millis() >= next) {
    next = millis() + 150;
    n++;
    Serial.print("answered ");
    Serial.println(nrfSend("nrf " + String(n)));
    loraSend("lora " + String(n));
  }
  String text;
  while (nrfReceive(text)) {
    Serial.println("nrf got " + text);
    if (!asks) nrfSend(text + " back");
  }
  if (loraReceive(text)) {
    Serial.println("lora got " + text + " at " + String(loraSignal()));
    if (!asks) loraSend(text + " back");
  }
  delay(1);
}
