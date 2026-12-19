# Готовит android-проект после `flutter create`:
# applicationId, minSdk, подпись ключом компании, WorkManager, иконки.
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "."
gradle = os.path.join(root, "android", "app", "build.gradle.kts")
s = open(gradle, encoding="utf-8").read()

s = re.sub(r'applicationId = "[^"]+"', 'applicationId = "ru.alchetech.store"', s)
s = re.sub(r"minSdk = [^\n]+", "minSdk = 26", s)

if "key.properties" not in s:
    # В Kotlin-скрипте сначала import, потом plugins { }, и только потом код.
    loader = (
        "\n\nval keystoreProperties = Properties()\n"
        "val keystorePropertiesFile = rootProject.file(\"key.properties\")\n"
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
        "}\n"
    )
    m = re.search(r"plugins \{.*?\n\}", s, re.S)
    if not m:
        sys.exit("НЕ ПОЛУЧИЛОСЬ: в build.gradle.kts нет блока plugins")
    s = s[: m.end()] + loader + s[m.end():]
    # Внутри Gradle слово java занято, поэтому классы подключаем через import.
    s = "import java.util.Properties\nimport java.io.FileInputStream\n\n" + s
    s = s.replace(
        "    buildTypes {",
        "    signingConfigs {\n"
        "        create(\"release\") {\n"
        "            keyAlias = keystoreProperties[\"keyAlias\"] as String?\n"
        "            keyPassword = keystoreProperties[\"keyPassword\"] as String?\n"
        "            storeFile = (keystoreProperties[\"storeFile\"] as String?)?.let { file(it) }\n"
        "            storePassword = keystoreProperties[\"storePassword\"] as String?\n"
        "        }\n"
        "    }\n\n"
        "    buildTypes {",
        1,
    )
    s = s.replace(
        'signingConfig = signingConfigs.getByName("debug")',
        'signingConfig = signingConfigs.getByName("release")',
    )

# Правила для R8 (android/app/proguard-rules.pro) — подключаем явно.
if "proguard-rules.pro" not in s:
    s = s.replace(
        'signingConfig = signingConfigs.getByName("release")',
        'signingConfig = signingConfigs.getByName("release")\n'
        '            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
        1,
    )

if "work-runtime-ktx" not in s:
    s += '\ndependencies {\n    implementation("androidx.work:work-runtime-ktx:2.10.0")\n}\n'

open(gradle, "w", encoding="utf-8").write(s)

for need in ['applicationId = "ru.alchetech.store"', "minSdk = 26", "proguard-rules.pro",
             'getByName("release")', "work-runtime-ktx"]:
    if need not in s:
        sys.exit("НЕ ПОЛУЧИЛОСЬ поправить build.gradle.kts: нет " + need)

# Иконки из assets/icon.png
from PIL import Image  # noqa: E402

src = Image.open(os.path.join(root, "assets", "icon.png")).convert("RGBA")
sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
for name, px in sizes.items():
    d = os.path.join(root, "android", "app", "src", "main", "res", "mipmap-" + name)
    os.makedirs(d, exist_ok=True)
    src.resize((px, px), Image.LANCZOS).save(os.path.join(d, "ic_launcher.png"))

print("android-проект подготовлен")
