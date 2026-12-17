# Pardus Süreç ve Kaynak İzleyici

BLM0365 Linux Araçları ve Kabuk Programlama dersi 2026-2027 Güz dönemi projesi.
(Kısa tanıtım: ne yapıyor, kime yarıyor.)

## Özellikler
- En çok işlemci ve bellek kullanan süreçleri listeleme
- Süreci durdurma, devam ettirme, sonlandırma, önceliğini değiştirme
- CPU, bellek ve disk için eşik uyarısı ve ölçümleri CSV'ye kaydetme
- Özet rapor üretme
- Raporu cron ile zamanlama
- Üç kip: GUI (Zenity), TUI (whiptail), CLI

## Kurulum
(Depoyu klonlama veya zip indirme, çalıştırma izni verme adımları.)

## Bağımlılıklar
`bash`, `procps` (ps, free), `gawk`, `coreutils` (df), `zenity`, `whiptail`, `cron`
(Kurulum komutu: `sudo apt install ...`)

## Kullanım
### CLI
(Örnek komutlar: `./arac.sh --cpu`, `--rapor`, `--cron-ekle 5` ...)
### TUI
(Nasıl açılır, ekran görüntüsü)
### GUI
(Nasıl açılır, ekran görüntüsü)

## Ayarlar
(`config/arac.conf` içindeki değerler ve anlamları.)

## Zorunlu özellikler tablosu
(Yukarıdaki tablo)

## Proje yapısı
(Dosya ağacı)

## Tanıtım videosu
(YouTube bağlantısı)

## Test edilen ortam
(Pardus sürümü ve masaüstü)

## Bilinen sorunlar
(Varsa; örneğin ShellCheck'in `yardim_goster` ile ilgili bilgi uyarıları.)
