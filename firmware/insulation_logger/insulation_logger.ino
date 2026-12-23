/*
  ============================================================
  insulation_logger.ino
  جهاز قياس عزل الطوب — NodeMCU ESP8266 + 3 حساسات DS18B20
  ------------------------------------------------------------
  • 3 حساسات على نفس سلك الـ 1-Wire على طرف D4 (GPIO2)
  • مقاومة 4.7 كيلو بين D4 و 3V3 (pull-up)
  • قراية كل 5 دقايق وتخزين CSV على فلاشة البورد
  • الوقت من NTP لو فيه واي فاي، ولو مفيش: UP+ (عدّاد من أول تشغيل)
  • صفحة ويب على شبكة البورد نفسه + لينك تحميل الملف
  • لو حساس فصل من السلك: التانيين يكملوا والقراية الناقصة تتكتب NA
  ============================================================
  المكتبات المطلوبة (Arduino IDE > Sketch > Include Library > Manage Libraries):
    OneWire            — Paul Stoffregen
    DallasTemperature  — Miles Burton
    LittleFS           — مدمجة مع ESP8266 core 3.x (مش محتاجة تنزيل)
  ============================================================
*/

#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <LittleFS.h>
#include <OneWire.h>
#include <DallasTemperature.h>
#include <time.h>

// ================= 1) الإعدادات اللي تغيّرها =================

// شبكة البيت (اختياري). سيبها فاضية لو مش عايز وقت من النت.
const char* STA_SSID = "";
const char* STA_PASS = "";

// شبكة البورد نفسه
const char* AP_SSID = "InsulationRig";
// ⚠️ لازم تغيّر القيمة دي لكلمة سر خاصة بك (8 حروف على الأقل) قبل التحميل على البورد.
// القيمة CHANGE_ME_AP_PASSWORD معروفة لأي حد، فالفيرموير مش بيشغّل الشبكة بيها.
// الشبكة مش هتقوم، والسيريال بيعرض السبب. تغييرها بعد كده محتاج فلاش جديد.
const char* AP_PASS = "CHANGE_ME_AP_PASSWORD";          // 8 حروف على الأقل

// كل قد إيه نقرا (5 دقايق)
const unsigned long SAMPLE_MS = 5UL * 60UL * 1000UL;
const uint16_t SAMPLE_INTERVAL_S = 300;   // نفس القيمة بالثواني (بتتبعت للتطبيق)
const char* FW_VERSION = "1.1";            // إصدار الفيرموير — بيتحط في رد الـ API (1.1: مسار /api/live)

// أقصى حجم لملف السجل قبل ما يتنقل لملف "قديم" (200 كيلو ≈ أكتر من 10 أيام)
const size_t LOG_MAX_BYTES = 200UL * 1024UL;

#define ONE_WIRE_PIN D4                    // GPIO2 — الطرف D4 على البورد

// ================= 2) عناوين الحساسات =================
// في أول تشغيل سيبها أصفار: البرنامج هياخد الحساسات بترتيب السلك
// ويطبع العناوين على السيريال وفي صفحة /scan.
// بعد كده الصق العناوين هنا واعمل فلاش تاني، علشان كل حساس يثبت على اسمه
// ومهما فصل ووصل مايتلخبطش.
uint8_t ADDR_FOAM[8]    = {0, 0, 0, 0, 0, 0, 0, 0};   // جو غرفة الطوب الفوم
uint8_t ADDR_NORMAL[8]  = {0, 0, 0, 0, 0, 0, 0, 0};   // جو غرفة الطوب العادي
uint8_t ADDR_AMBIENT[8] = {0, 0, 0, 0, 0, 0, 0, 0};   // الهوا بره (في الضل)

// ================= 3) أدوات =================

OneWire oneWire(ONE_WIRE_PIN);
DallasTemperature ds(&oneWire);
ESP8266WebServer server(80);

const char* LOG_FILE = "/log.csv";
const char* LOG_OLD  = "/log_old.csv";
const char* BOOT_FILE = "/boot.txt";

unsigned long lastSampleMs = 0;
unsigned long lastStaTryMs  = 0;
bool ntpConfigured = false;
uint32_t bootCount = 0;
uint8_t  sensorsFound = 0;

// نتيجة القراية اللحظية (مسار /api/live)
struct LiveRead {
  float foam;
  float normal;
  float ambient;
  String flags;
  unsigned long readMs;
};

// آخر قراية، بتتعرض على الصفحة
float  gFoam = NAN, gNormal = NAN, gAmbient = NAN;
String gLastTs = "--";
String gLastFlags = "--";

// ================= 4) دوال مساعدة =================

bool addrSet(const uint8_t* a) {
  for (int i = 0; i < 8; i++) if (a[i] != 0) return true;
  return false;
}

String addrStr(const uint8_t* a) {
  if (!addrSet(a)) return "—";
  char b[24];
  snprintf(b, sizeof(b), "%02X%02X%02X%02X%02X%02X%02X%02X",
           a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
  return String(b);
}

// هل الوقت جاي من النت؟
bool ntpValid() {
  return time(nullptr) > 1700000000;   // أي تاريخ بعد 2023 = NTP شغال
}

// نص الوقت اللي يتحط في الملف
String tsString() {
  if (ntpValid()) {
    time_t now = time(nullptr);
    struct tm tmv;
    localtime_r(&now, &tmv);
    char b[20];
    strftime(b, sizeof(b), "%Y-%m-%d %H:%M:%S", &tmv);
    return String(b);
  }
  // مفيش نت: نكتب عدّاد التشغيل
  unsigned long s = millis() / 1000UL;
  char b[26];
  snprintf(b, sizeof(b), "UP+%lud%02lu:%02lu:%02lu",
           s / 86400UL, (s % 86400UL) / 3600UL, (s % 3600UL) / 60UL, s % 60UL);
  return String(b);
}

String tempStr(float t) {
  if (isnan(t)) return "NA";
  char b[10];
  snprintf(b, sizeof(b), "%.2f", t);
  return String(b);
}

// قراية حساس واحد بالعنوان. لو مش موجود على السلك أو قرايته غلط ترجع NAN
float readOne(const uint8_t* addr) {
  if (!addrSet(addr)) return NAN;
  if (!ds.isConnected(addr)) return NAN;
  float t = ds.getTempC(addr);
  if (t == DEVICE_DISCONNECTED_C || isnan(t) || t < -55.0 || t > 125.0) return NAN;
  return t;
}

// لو العناوين كلها أصفار: نوزّع الحساسات بترتيب السلك ونطبع عناوينها
void resolveAddresses() {
  bool anySet = addrSet(ADDR_FOAM) || addrSet(ADDR_NORMAL) || addrSet(ADDR_AMBIENT);
  if (anySet) return;                         // العناوين متحددة من الكود
  uint8_t a[8];
  if (ds.getAddress(a, 0)) memcpy(ADDR_FOAM, a, 8);
  if (ds.getAddress(a, 1)) memcpy(ADDR_NORMAL, a, 8);
  if (ds.getAddress(a, 2)) memcpy(ADDR_AMBIENT, a, 8);
  Serial.println(F("=== وضع التوزيع التلقائي: العناوين دي اتاخدت بترتيب السلك ==="));
  Serial.println("FOAM    = " + addrStr(ADDR_FOAM));
  Serial.println("NORMAL  = " + addrStr(ADDR_NORMAL));
  Serial.println("AMBIENT = " + addrStr(ADDR_AMBIENT));
  Serial.println(F("الصقهم في أول الشيت واعمل فلاش تاني لتثبيت الأسماء."));
}

// ================= 5) ملف السجل =================

void writeHeaderIfNeeded() {
  if (LittleFS.exists(LOG_FILE)) return;
  File f = LittleFS.open(LOG_FILE, "w");
  if (!f) return;
  f.println(F("time,clock,boot,foam_C,normal_C,ambient_C,flags"));
  f.close();
}

void rotateIfNeeded() {
  File f = LittleFS.open(LOG_FILE, "r");
  if (!f) return;
  size_t sz = f.size();
  f.close();
  if (sz <= LOG_MAX_BYTES) return;
  // ننقل الملف الحالي لملف قديم (بنسيب نسخة واحدة بس) ونبدأ ملف جديد
  if (LittleFS.exists(LOG_OLD)) LittleFS.remove(LOG_OLD);
  LittleFS.rename(LOG_FILE, LOG_OLD);
  writeHeaderIfNeeded();
  Serial.println(F("تم تدوير ملف السجل (الملف القديم في /log_old.csv)"));
}

void appendLine(const String& line) {
  File f = LittleFS.open(LOG_FILE, "a");
  if (!f) { Serial.println(F("مش قادر أفتح ملف السجل!")); return; }
  f.println(line);
  f.close();
}

// ================= 6) القراية والتسجيل =================

void takeSample() {
  // إعادة مسح السلك كل ساعة، وكمان لو عدد الحساسات اتغير
  static uint8_t counter = 0;
  counter++;
  ds.begin();
  sensorsFound = ds.getDeviceCount();
  if (counter >= 12) { counter = 0; resolveAddresses(); }

  ds.requestTemperatures();          // تحويل واحد لكل الحساسات

  gFoam    = readOne(ADDR_FOAM);
  gNormal  = readOne(ADDR_NORMAL);
  gAmbient = readOne(ADDR_AMBIENT);

  String flags = "";
  if (isnan(gFoam))    flags += "MISS:foam ";
  if (isnan(gNormal))  flags += "MISS:normal ";
  if (isnan(gAmbient)) flags += "MISS:ambient ";
  if (flags.length() == 0) flags = "OK";
  flags.trim();

  gLastTs = tsString();
  gLastFlags = flags;

  String line = gLastTs + ",";
  line += (ntpValid() ? "NTP" : "UP") + String(",");
  line += String(bootCount) + ",";
  line += tempStr(gFoam) + ",";
  line += tempStr(gNormal) + ",";
  line += tempStr(gAmbient) + ",";
  line += flags;

  appendLine(line);
  Serial.println(line);
  rotateIfNeeded();
}

// ================= 6.5) القراية اللحظية =================
// قراية على الطلب للتلات حساسات، من غير ما تتكتب في السجل.
// التطبيق بيناديها في الوضع الحي (كل ثانيتين). التحويل نفسه بياخد
// حوالي 750 مللي ثانية عند دقة 12 بت، فالرد بيوضّح read_ms.
LiveRead readLive() {
  LiveRead r;
  r.foam = NAN; r.normal = NAN; r.ambient = NAN;

  // لو العناوين لسه مش متحددة (أول تشغيل)، نحددها زي ما takeSample بيعمل
  if (!addrSet(ADDR_FOAM) || !addrSet(ADDR_NORMAL) || !addrSet(ADDR_AMBIENT)) {
    ds.begin();
    sensorsFound = ds.getDeviceCount();
    resolveAddresses();
  }

  unsigned long t0 = millis();
  ds.requestTemperatures();            // تحويل واحد لكل الحساسات على السلك
  r.foam    = readOne(ADDR_FOAM);
  r.normal  = readOne(ADDR_NORMAL);
  r.ambient = readOne(ADDR_AMBIENT);
  r.readMs  = millis() - t0;

  if (isnan(r.foam))    r.flags += "MISS:foam ";
  if (isnan(r.normal))  r.flags += "MISS:normal ";
  if (isnan(r.ambient)) r.flags += "MISS:ambient ";
  if (r.flags.length() == 0) r.flags = "OK";
  r.flags.trim();
  return r;
}

// ================= 7) صفحة الويب =================

String htmlPage() {
  String h;
  h.reserve(2600);
  h += F("<!DOCTYPE html><html lang='ar' dir='rtl'><head><meta charset='utf-8'>"
         "<meta name='viewport' content='width=device-width,initial-scale=1'>"
         "<title>قياس عزل الطوب</title><style>"
         "body{font-family:system-ui,Tahoma,Arial;background:#f2f4f7;margin:0;padding:16px;color:#111}"
         "h1{font-size:19px;margin:0 0 4px}.sub{color:#666;font-size:13px;margin-bottom:14px}"
         ".card{background:#fff;border-radius:12px;padding:12px 14px;margin-bottom:10px;"
         "box-shadow:0 1px 3px rgba(0,0,0,.08);display:flex;justify-content:space-between;align-items:center}"
         ".n{font-size:14px;color:#444}.v{font-size:26px;font-weight:700}"
         ".a{font-size:11px;color:#888;font-family:monospace}"
         ".warn{background:#fff3cd;color:#7a5b00;padding:10px 12px;border-radius:10px;font-size:13px;margin-bottom:12px}"
         "a.btn{display:block;text-align:center;background:#1565c0;color:#fff;text-decoration:none;"
         "padding:13px;border-radius:10px;font-size:15px;margin-top:6px}"
         "a.s{background:#eef1f5;color:#1565c0;font-size:13px;padding:9px}"
         "</style></head><body>");
  h += F("<h1>قياس عزل الطوب</h1><div class='sub'>");
  h += gLastTs;
  h += F(" — ");
  h += (ntpValid() ? F("وقت من النت (NTP)") : F("عدّاد تشغيل — مفيش نت"));
  h += F(" — تشغيل رقم ");
  h += String(bootCount);
  h += F(" — حساسات على السلك: ");
  h += String(sensorsFound);
  h += F("</div>");

  if (gLastFlags != "OK") {
    h += F("<div class='warn'>فيه قراية ناقصة: ");
    h += gLastFlags;
    h += F("<br>راجع السلك بتاع الحساس الناقص — الباقي بيسجل عادي.</div>");
  }

  const char* names[3] = {"غرفة الطوب الفوم", "غرفة الطوب العادي", "الهوا بره (في الضل)"};
  float vals[3] = {gFoam, gNormal, gAmbient};
  const uint8_t* addrs[3] = {ADDR_FOAM, ADDR_NORMAL, ADDR_AMBIENT};
  for (int i = 0; i < 3; i++) {
    h += F("<div class='card'><div><div class='n'>");
    h += names[i];
    h += F("</div><div class='a'>");
    h += addrStr(addrs[i]);
    h += F("</div></div><div class='v'>");
    h += isnan(vals[i]) ? F("—") : tempStr(vals[i]) + F(" &deg;C");
    h += F("</div></div>");
  }

  h += F("<a class='btn' href='/log.csv'>تحميل ملف القراءات (CSV)</a>");
  h += F("<a class='btn s' href='/log_old.csv'>الملف القديم (لو موجود)</a>");
  h += F("<a class='btn s' href='/scan'>كل الحساسات على السلك</a>");
  h += F("<a class='btn s' href='/api/latest'>آخر قراية (JSON)</a>");
  h += F("<a class='btn s' href='/api/live'>قراية لحظية (JSON — /api/live)</a>");
  h += F("<a class='btn s' href='/api/history?limit=288'>القرايات المحفوظة 24 ساعة (JSON)</a>");
  h += F("<div class='sub' style='margin-top:14px'>الصفحة بتتحدث لوحدها كل 30 ثانية. "
         "القراية كل 5 دقايق.</div></body></html>");
  return h;
}

// ================= 7.5) أدوات الـ JSON =================

// نرجع الحقل رقم n من سطر CSV (مفصول بفاصلة)
String csvField(const String& s, uint8_t n) {
  int pos = 0;
  for (uint8_t i = 0; i < n; i++) {
    pos = s.indexOf(',', pos);
    if (pos < 0) return "";
    pos++;
  }
  int end = s.indexOf(',', pos);
  if (end < 0) end = s.length();
  return s.substring(pos, end);
}

// عدد سطور القرايات في الملف (من غير الهيدر وسطور #)
uint16_t countSamples() {
  File f = LittleFS.open(LOG_FILE, "r");
  if (!f) return 0;
  uint16_t n = 0;
  while (f.available()) {
    String l = f.readStringUntil('\n');
    l.trim();
    if (l.length() == 0 || l[0] == '#') continue;
    if (l.startsWith("time,")) continue;
    n++;
  }
  f.close();
  return n;
}

// رقم أو null لو الحساس كان مفصول
String numOrNull(const String& v) {
  if (v.length() == 0 || v == "NA") return "null";
  return v;
}

// ================= 8) مسارات السيرفر =================

void setupServer() {
  server.on("/", []() {
    server.sendHeader("Refresh", "30");
    server.send(200, "text/html; charset=utf-8", htmlPage());
  });

  // آخر قراية — للتطبيق (بيتسأل كل 30 ثانية)
  server.on("/api/latest", []() {
    String j = "{";
    j += "\"ok\":true,";
    j += "\"fw\":\"" + String(FW_VERSION) + "\",";
    j += "\"time\":\"" + gLastTs + "\",";
    j += "\"clock\":\"" + String(ntpValid() ? "NTP" : "UP") + "\",";
    j += "\"boot\":" + String(bootCount) + ",";
    j += "\"sensors\":" + String(sensorsFound) + ",";
    j += "\"interval_s\":" + String(SAMPLE_INTERVAL_S) + ",";
    j += "\"latest\":{";
    j += "\"f\":" + (isnan(gFoam) ? String("null") : tempStr(gFoam)) + ",";
    j += "\"n\":" + (isnan(gNormal) ? String("null") : tempStr(gNormal)) + ",";
    j += "\"a\":" + (isnan(gAmbient) ? String("null") : tempStr(gAmbient)) + ",";
    j += "\"x\":\"" + gLastFlags + "\"}";
    j += "}";
    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.send(200, "application/json", j);
  });

  // قراية لحظية — الوضع الحي في التطبيق (كل ثانيتين).
  // مش بتتكتب في السجل: السجل بيفضل كل 5 دقايق زي ما هو.
  server.on("/api/live", []() {
    LiveRead r = readLive();
    String j = "{";
    j += "\"ok\":true,";
    j += "\"live\":true,";
    j += "\"fw\":\"" + String(FW_VERSION) + "\",";
    j += "\"time\":\"" + tsString() + "\",";
    j += "\"clock\":\"" + String(ntpValid() ? "NTP" : "UP") + "\",";
    j += "\"boot\":" + String(bootCount) + ",";
    j += "\"sensors\":" + String(sensorsFound) + ",";
    j += "\"interval_s\":" + String(SAMPLE_INTERVAL_S) + ",";
    j += "\"read_ms\":" + String(r.readMs) + ",";
    j += "\"miss\":{";
    j += "\"foam\":" + String(isnan(r.foam) ? "true" : "false") + ",";
    j += "\"normal\":" + String(isnan(r.normal) ? "true" : "false") + ",";
    j += "\"ambient\":" + String(isnan(r.ambient) ? "true" : "false") + "},";
    j += "\"latest\":{";
    j += "\"f\":" + (isnan(r.foam) ? String("null") : tempStr(r.foam)) + ",";
    j += "\"n\":" + (isnan(r.normal) ? String("null") : tempStr(r.normal)) + ",";
    j += "\"a\":" + (isnan(r.ambient) ? String("null") : tempStr(r.ambient)) + ",";
    j += "\"x\":\"" + r.flags + "\"}";
    j += "}";
    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.sendHeader("Cache-Control", "no-store");
    server.send(200, "application/json", j);
  });

  // القرايات المحفوظة (آخر limit قراية — الافتراضي 288 = 24 ساعة)
  // بنقرا الملف على مرتين: مرة نعدّ السطور ومرة نبعت، علشان الملف يبقى أكبر من الرام
  server.on("/api/history", []() {
    uint16_t limit = 288;
    if (server.hasArg("limit")) {
      long v = server.arg("limit").toInt();
      if (v > 0) limit = (v > 2000) ? 2000 : (uint16_t)v;
    }
    uint16_t total = countSamples();
    uint16_t send = (total > limit) ? limit : total;
    uint16_t skip = total - send;

    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.setContentLength(CONTENT_LENGTH_UNKNOWN);
    server.send(200, "application/json", "");

    String buf;
    buf.reserve(900);
    buf += "{\"ok\":true,\"fw\":\"" + String(FW_VERSION) + "\",";
    buf += "\"interval_s\":" + String(SAMPLE_INTERVAL_S) + ",";
    buf += "\"clock\":\"" + String(ntpValid() ? "NTP" : "UP") + "\",";
    buf += "\"count\":" + String(send) + ",\"samples\":[";

    File f = LittleFS.open(LOG_FILE, "r");
    if (f) {
      uint16_t seen = 0, written = 0;
      while (f.available()) {
        String l = f.readStringUntil('\n');
        l.trim();
        if (l.length() == 0 || l[0] == '#' || l.startsWith("time,")) continue;
        seen++;
        if (seen <= skip) continue;

        String o = "{\"t\":\"" + csvField(l, 0) + "\",";
        o += "\"b\":" + String(csvField(l, 2).toInt()) + ",";
        o += "\"f\":" + numOrNull(csvField(l, 3)) + ",";
        o += "\"n\":" + numOrNull(csvField(l, 4)) + ",";
        o += "\"a\":" + numOrNull(csvField(l, 5)) + ",";
        o += "\"x\":\"" + csvField(l, 6) + "\"}";

        if (written) buf += ",";
        buf += o;
        written++;
        if (buf.length() > 700) { server.sendContent(buf); buf = ""; }
      }
      f.close();
    }
    buf += "]}";
    server.sendContent(buf);
    server.sendContent("");        // قفل الرد
  });

  // توافق مع الاسم القديم
  server.on("/api.json", []() {
    server.sendHeader("Location", "/api/latest");
    server.send(302, "text/plain", "");
  });

  server.on("/scan", []() {
    String h = F("<!DOCTYPE html><html lang='ar' dir='rtl'><head><meta charset='utf-8'>"
                 "<title>الحساسات</title><style>body{font-family:Tahoma,Arial;padding:16px}"
                 "td,th{padding:6px 10px;border-bottom:1px solid #ddd;text-align:right}"
                 "code{background:#eee;padding:2px 6px;border-radius:4px}</style></head><body>");
    h += F("<h2>الحساسات اللي على السلك</h2><table><tr><th>#</th><th>العنوان</th><th>القراية</th></tr>");
    uint8_t a[8];
    for (uint8_t i = 0; i < ds.getDeviceCount(); i++) {
      if (!ds.getAddress(a, i)) continue;
      float t = readOne(a);
      h += "<tr><td>" + String(i) + "</td><td><code>" + addrStr(a) + "</code></td><td>" +
           (isnan(t) ? String("—") : tempStr(t) + " &deg;C") + "</td></tr>";
    }
    h += F("</table><p>الأسماء الحالية:</p><ul>");
    h += "<li>فوم: <code>" + addrStr(ADDR_FOAM) + "</code></li>";
    h += "<li>عادي: <code>" + addrStr(ADDR_NORMAL) + "</code></li>";
    h += "<li>بره: <code>" + addrStr(ADDR_AMBIENT) + "</code></li></ul>";
    h += F("<p><a href='/'>رجوع</a></p></body></html>");
    server.send(200, "text/html; charset=utf-8", h);
  });

  server.on("/log.csv", []() {
    if (!LittleFS.exists(LOG_FILE)) { server.send(404, "text/plain", "no log yet"); return; }
    File f = LittleFS.open(LOG_FILE, "r");
    server.sendHeader("Content-Disposition", "attachment; filename=log.csv");
    server.streamFile(f, "text/csv");
    f.close();
  });

  server.on("/log_old.csv", []() {
    if (!LittleFS.exists(LOG_OLD)) { server.send(404, "text/plain", "no old log"); return; }
    File f = LittleFS.open(LOG_OLD, "r");
    server.sendHeader("Content-Disposition", "attachment; filename=log_old.csv");
    server.streamFile(f, "text/csv");
    f.close();
  });

  server.onNotFound([]() { server.send(404, "text/plain", "not found"); });
  server.begin();
}

// ================= 9) التشغيل =================

// هل كلمة سر الشبكة اتظبطت؟ fail-closed: الشبكة مش بتقوم بالبديل ولا بكلمة سر فاضية/قصيرة.
bool apPasswordReady() {
  if (strstr(AP_PASS, "CHANGE_ME") != NULL) return false;   // البديل أو أي نسخة ناقصة منه
  const size_t n = strlen(AP_PASS);
  return (n >= 8 && n <= 63);          // ESP8266 بيرفض أقل من 8 حروف وأكتر من 63
}

void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println();
  Serial.println(F("=== بدء جهاز قياس عزل الطوب ==="));

  if (!LittleFS.begin()) {
    Serial.println(F("LittleFS مش اتعمل! جرّب: Tools > Erase Flash > All Flash Contents ثم فلاش تاني"));
  }

  // عدّاد التشغيل (يعلّمنا كل ما البورد يقطع، لأن وقت UP+ بيرجع من الصفر)
  File bf = LittleFS.open(BOOT_FILE, "r");
  if (bf) { bootCount = bf.parseInt(); bf.close(); }
  bootCount++;
  bf = LittleFS.open(BOOT_FILE, "w");
  if (bf) { bf.print(bootCount); bf.close(); }
  Serial.print(F("رقم التشغيل: ")); Serial.println(bootCount);

  ds.begin();
  ds.setResolution(12);
  sensorsFound = ds.getDeviceCount();
  Serial.print(F("عدد الحساسات على السلك: ")); Serial.println(sensorsFound);
  resolveAddresses();

  writeHeaderIfNeeded();
  // سطر تعليق بيفصل كل تشغيل عن اللي قبله (بيتجاهله إكسل عادة)
  File f = LittleFS.open(LOG_FILE, "a");
  if (f) { f.println("# boot " + String(bootCount) + " at " + tsString()); f.close(); }

  // شبكة البورد — شغالة على طول، سواء فيه نت أو لأ
  if (!apPasswordReady()) {
    // fail-closed: الباسورد لسه البديل أو فاضي — مش بنفتح شبكة مفتوحة ولا بكلمة سر معروفة.
    // لو بيانات الشبكة مش صالحة، الشبكة مش هتقوم وسبب الفشل هيظهر على السيريال.
    Serial.println(F("!!! كلمة سر الشبكة مش متظبطة (لسه CHANGE_ME_AP_PASSWORD أو فاضية)."));
    Serial.println(F("!!! الشبكة مش هتقوم. غيّر AP_PASS في الكود واعمل فلاش تاني."));
  } else {
    WiFi.mode(STA_SSID[0] ? WIFI_AP_STA : WIFI_AP);
    WiFi.softAP(AP_SSID, AP_PASS);
    Serial.print(F("شبكة البورد: ")); Serial.println(AP_SSID);
    Serial.print(F("افتح: http://")); Serial.println(WiFi.softAPIP());
  }

  if (STA_SSID[0]) {
    WiFi.begin(STA_SSID, STA_PASS);
    lastStaTryMs = millis();
  }

  setupServer();

  // أول قراية بعد 5 ثواني
  lastSampleMs = millis() - SAMPLE_MS + 5000UL;
}

void loop() {
  server.handleClient();

  // محاولة نت للوقت (NTP) — لو فشلت بنكمل بعدّاد التشغيل
  if (STA_SSID[0] && !ntpConfigured && WiFi.status() == WL_CONNECTED) {
    configTime("EET-2", "pool.ntp.org", "time.google.com");
    ntpConfigured = true;
    Serial.println(F("واي فاي متصل — بجيب الوقت من النت"));
  }
  if (STA_SSID[0] && WiFi.status() != WL_CONNECTED && millis() - lastStaTryMs > 600000UL) {
    lastStaTryMs = millis();
    WiFi.begin(STA_SSID, STA_PASS);
  }

  if (millis() - lastSampleMs >= SAMPLE_MS) {
    lastSampleMs = millis();
    takeSample();
  }

  delay(2);
}
