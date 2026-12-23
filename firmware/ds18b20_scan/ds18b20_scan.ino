/*
  ============================================================
  ds18b20_scan.ino  —  أداة صغيرة (اختيارية) لمعرفة عناوين الحساسات
  ------------------------------------------------------------
  بتتشغل لوحدها على نفس البورد، تطبع كل حساس على السلك:
  رقمه، عنوانه (8 بايت)، وقرايته.
  الغرض منها: تعرف مين فوم ومين عادي ومين بره قبل ما تحط
  العناوين في insulation_logger.ino.

  التوصيل: نفس التوصيل — الحساسات على D4 مع مقاومة 4.7k لـ 3V3.
  بعد الفلاش: افتح Serial Monitor على 115200.
  ============================================================
*/

#include <OneWire.h>
#include <DallasTemperature.h>

#define ONE_WIRE_PIN D4

OneWire oneWire(ONE_WIRE_PIN);
DallasTemperature ds(&oneWire);

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println();
  Serial.println(F("=== مسح الحساسات على السلك (1-Wire) ==="));
  ds.begin();
}

void loop() {
  ds.begin();                       // مسح جديد كل مرة (بتشوف أي حساس اتوصل)
  uint8_t n = ds.getDeviceCount();
  Serial.print(F("عدد الحساسات: "));
  Serial.println(n);

  if (n == 0) {
    Serial.println(F("مفيش حساس! راجع: DATA على D4، VDD على 3V3، GND على GND، والمقاومة 4.7k بين D4 و3V3."));
  } else {
    ds.requestTemperatures();
    uint8_t a[8];
    for (uint8_t i = 0; i < n; i++) {
      if (!ds.getAddress(a, i)) continue;
      char buf[24];
      snprintf(buf, sizeof(buf), "%02X%02X%02X%02X%02X%02X%02X%02X",
               a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
      float t = ds.getTempC(a);
      Serial.print(F("حساس "));
      Serial.print(i);
      Serial.print(F("  العنوان: "));
      Serial.print(buf);
      Serial.print(F("  القراية: "));
      if (t == DEVICE_DISCONNECTED_C || isnan(t)) Serial.println(F("مفصول"));
      else { Serial.print(t, 2); Serial.println(F(" C")); }
    }
    Serial.println(F("--- غطّي حساس واحد بإيدك: اللي قرايته تعلى هو اللي في إيدك ---"));
  }
  Serial.println();
  delay(3000);
}
