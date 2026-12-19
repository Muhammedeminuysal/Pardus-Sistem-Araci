# Pardus Süreç ve Kaynak İzleyici

BLM0365 Linux Araçları ve Kabuk Programlama dersi, 2026-2027 Güz dönemi projesi.

**Hazırlayan: Muhammed Emin UYSAL - 23360859045**

Bu proje, Pardus üzerinde çalışan, tamamen Bash ile yazılmış bir **süreç ve kaynak izleme aracı**. Bilgisayarda hangi programın işlemciyi ve belleği yorduğunu gösteriyor, istediğin süreci durdurup devam ettirmene veya sonlandırmana izin veriyor, sistemin CPU, bellek ve disk kullanımını düzenli olarak kaydedip rapor çıkarıyor. İşi yapan her şey `arac.sh` içindeki kendi fonksiyonlarım.

Aracı üç farklı şekilde kullanabilme imkanı sunar. Bunlar: pencereli arayüzle, terminal menüsüyle ya da hiç arayüz açmadan komut satırından. Üçü de hemen hemen aynı fonksiyonları çalıştırıyor benzer sonuçlar elde edebiliriz her biri için.

## İçindekiler

1. [Neler yapabiliyor?](#neler-yapabiliyor)
2. [Benim eklediklerim](#benim-eklediklerim)
3. [Kurulum ve bağımlılıklar](#kurulum-ve-bağımlılıklar)
4. [Kullanım](#kullanım)
5. [Ayar dosyası](#ayar-dosyası)
6. [Cron ile otomatik çalıştırma](#cron-ile-otomatik-çalıştırma)
7. [Zorunlu özellikler tablosu](#zorunlu-özellikler-tablosu)
8. [Proje yapısı](#proje-yapısı)
9. [Test edilen ortam](#test-edilen-ortam)
10. [Bilinen sınırlar](#bilinen-sınırlar)
11. [Tanıtım videosu](#tanıtım-videosu)

## Neler yapabiliyor?

- **En çok kaynak kullananları listeler:** İşlemciyi ve belleği en çok yoran süreçleri tablo halinde gösterir.
- **Süreçleri yönetir:** Bir ya da birden fazla süreci durdurur, devam ettirir veya sonlandırır.
- **Önceliği değiştirir:** Bir sürece daha önce ya da daha sonra çalışma sırası verir.
- **Ölçüm alır:** CPU, bellek ve disk doluluğunu ölçüp CSV dosyasına ekler, belirlenen eşik aşılırsa uyarı verir.
- **Rapor üretir:** Biriken ölçümlerden ortalama, en yüksek değer ve eşik aşım sayısını çıkarır.
- **Zamanlanabilir:** Raporu cron'a ekleyip arka planda kendi kendine çalıştırabilirsin.
- **Her şeyi kaydeder:** Yapılan işlemler ve hatalar tarihle birlikte log dosyasına yazılır.

## Benim eklediklerim

Ödevin istediği özelliklerin yanında, kullanırken ihtiyaç duyduğum şeyleri de ekledim. Bunlar iki türlü: bazıları ödevde hiç olmayan yeni işlevler, bazıları da ödevde istenen bir özelliği kendi kullanımıma göre biçimlendirdiğim yerler. Neyin ödevden geldiğini, neyin benim fikrim olduğunu karıştırmamak için ikisini ayrı yazdım.

### Ödevde olmayan, ihtiyaçtan eklediklerim

### İşlem geçmişi (`--gecmis`)

Birkaç süreci durdurup sonra "hangisini durdurmuştum, hangisini sonlandırmıştım, hangisi kendiliğinden bitti?" diye düşündüğüm oldu. Bunun için araç artık durdur, devam ve sonlandır işlemlerinin hepsini tarihiyle birlikte bir dosyaya yazıyor ve `--gecmis` dediğinde iki şey gösteriyor: **ne yaptığını** ve o süreçlerin **şu an ne durumda olduğunu**.

Örnek çıktı:

```
=== Yapılan işlemler ===
2026-12-17 13:30:25  durdur     PID 12595   sleep
2026-12-17 13:30:32  durdur     PID 12596   sleep
2026-12-17 13:30:58  sonlandir  PID 12596   sleep

=== Süreçlerin şu anki durumu ===
PID 12595   sleep    son işlem: durdur     şu an: durdurulmuş durumda
PID 12596   sleep    son işlem: sonlandir  şu an: sonlandırıldı (süreç artık yok)
```

Yani bir sürece "sonlandır" dediysen ve süreç gerçekten kapandıysa "sonlandırıldı" yazıyor. Süreç sinyali yok sayıp açık kalmışsa bunu da açıkça söylüyor.

### Geçmişi temizleme (`--gecmis-temizle`)

Geçmiş zamanla uzayıp karışıyor, o yüzden temizleme seçeneği ekledim:

```bash
./arac.sh --gecmis-temizle       # geçmişin tamamını siler
./arac.sh --gecmis-temizle 5     # sadece son 5 kaydı siler
```

Sayı vermezsen hepsi gider, sayı verirsen sadece son o kadar işlem silinir (örneğin yanlışlıkla bir süreci durdurduysan o kayıtlar temizlenir). Kayıt sayısından büyük bir sayı yazarsan hepsi silinir, saçma bir değer yazarsan (`abc`, `0`) anlaşılır bir hata mesajı verir.

### Durdurulmuş süreci de sonlandırabilmek

Linux'ta durdurulmuş bir süreç, sonlandırma isteğini ancak **devam ettirildiğinde** işleyebiliyor. İlk yazdığım hâlde bir süreci durdurup "sonlandır" dediğimde araç "uygulandı" diyordu ama süreç hâlâ duruyordu, `devam` deyince bir anda kapanıyordu. Şimdi araç sonlandırırken sürece arka planda devam sinyali de gönderiyor ve gerçekten kapanana kadar kısa süre bekliyor. Çalışan süreç de durdurulmuş süreç de aynı şekilde hemen sonlanıyor.

#### Yardım ekranında dosya yolları

`--yardim` sadece komutları değil, aracın kullandığı dosyaların (log, CSV, rapor, işlem kaydı, ayar) nerede olduğunu ve şu anki eşik değerlerini de gösteriyor. Bir dosyayı arayıp durmaya gerek kalmıyor. Ayar dosyasında bir yolu değiştirirsem yardım ekranı da kendiliğinden güncelleniyor.

### Ödevde istenen, ama kendi ihtiyacıma göre yaptıklarım

#### Öncelik değiştirme: önce sıra, sonra seçim

Ödev, süreç önceliğini değiştirebilmeyi istiyordu. En kolay yol, kullanıcıya bir PID ve bir nice sayısı sormaktı. Ama kullanırken "kaç yazayım?" diye kalıyordum: nice değeri tek başına, sürecin diğerlerine göre nerede durduğunu söylemiyor. Bir sürecin önüne geçmek istiyorsam önce önünde kimlerin olduğunu görmem gerekiyordu. Bu yüzden araç önce süreci **kaçıncı sırada** olduğuyla birlikte gösteriyor, sürecin önündeki işleri sırayla listeliyor (seçilen satır `<<< SEÇİLEN SÜREÇ` diye işaretleniyor) ve ancak ondan sonra "kaçıncı sıraya almak istiyorsun?" diye soruyor. Arkada nice değerini kendisi hesaplıyor, işlem bitince de gerçekte hangi sıraya geldiğini yazıyor.

```
PID 640 şu an 4 süreç içinde 3. sırada (1 = en yüksek öncelik)

SIRA   PID      NICE   CPU%   KOMUT
1      638      0      0.0    bash
2      639      0      0.0    sleep
3      640      0      0.0    sleep   <<< SEÇİLEN SÜREÇ
4      641      0      0.0    sleep
```

Sıralama kuralı basit: nice değeri küçük olan önce gelir, eşitse CPU'yu çok kullanan önce gelir. Normal kullanıcıda yalnızca kendi süreçlerin listelenir. Nice değerini doğrudan yazmak istersen eski usul `--nice PID DEĞER` de duruyor.

#### Cron ekleme ve kaldırma: crontab'ı elle düzenlemeden

Raporu zamanlamak ödevde istenen bir şeydi. Ama cron'un zamanlama satırı gözle okuması zor: beş ayrı zaman alanı, betiğin tam yolu, çıktının nereye yazılacağı... Elle yazarken bir yeri yanlış yazma ihtimalim yüksekti, ayrıca crontab dosyasını düzenlerken başka kayıtları bozmak da mümkün. O yüzden araç sadece "kaç dakikada bir?" diye soruyor, satırı kendisi hazırlayıp ekliyor.

Kendim koyduğum birkaç koruma var:

- Dakika 1 ile 59 arasında olmalı, başka bir değer reddediliyor.
- Kayıt zaten varsa ikinci kez eklenmiyor, böylece aynı iş üst üste çalışmıyor.
- Eklenen satırın sonunda aracın adıyla bir etiket var. Kaldırırken yalnızca bu etiketli satır siliniyor, crontab'daki başka işlerime dokunmuyor.
- Cron kurulu değilse bunu açıkça söyleyen bir hata mesajı veriyor.

TUI ve GUI'de "Cron kaydı ekle" seçince dakikayı soruyor, "Cron kaydını kaldır" ise doğrudan çalışıyor. Ayrıntıları aşağıdaki Cron bölümünde anlattım.

## Kurulum ve bağımlılıklar

### Bağımlılıklar

| Paket | Ne için? |
|---|---|
| `bash` | Betiğin kendisi |
| `procps` (`ps`, `free`, `renice`) | Süreç listesi, bellek ölçümü, öncelik |
| `gawk` | Tablo ve rapor düzenleme |
| `coreutils` (`df`, `head`, `tail`, `date`) | Disk ölçümü ve temel komutlar |
| `zenity` | Grafik arayüz (GUI) |
| `whiptail` | Terminal menüsü (TUI) |
| `cron` | Raporu zamanlamak için |

Pardus'ta büyük kısmı zaten kurulu gelir. Eksik olanları şu komutla kurabilirsin:

```bash
sudo apt update
sudo apt install zenity whiptail cron gawk procps
```

Araç eksik bir bağımlılık bulursa hangi paketin kurulması gerektiğini kendisi söylüyor.

### Kurulum

Git ile:

```bash
git clone https://github.com/Muhammedeminuysal/Pardus-Sistem-Araci.git
cd Pardus-Sistem-Araci
chmod +x arac.sh
./arac.sh --yardim
```

Git yoksa GitHub'daki **Code → Download ZIP** ile indirip açabilirsin:

```bash
unzip Pardus-Sistem-Araci-main.zip
cd Pardus-Sistem-Araci-main
chmod +x arac.sh
./arac.sh --yardim
```

## Kullanım

### Terminal menüsü (TUI)

```bash
./arac.sh --tui
```

`whiptail` ile açılan bir menü. Oklarla işlem seçiyorsun, gerekirse PID ya da sayı soruyor, sonucu bir kutuda gösteriyor, kaydırılabiliyor. Cancel ya da Esc ile çıkıyorsun.

> **Ekran görüntüsü:** ![TUI ana menü](screenshots/tui-menu.png)
> **Ekran görüntüsü:** ![TUI sonuç kutusu](screenshots/tui-sonuc.png)

### Grafik arayüz (GUI)

```bash
./arac.sh --gui
```

`zenity` ile açılan pencereli arayüz. Menüdeki işlemler TUI ile birebir aynı, sadece pencereler farklı: işlem listesinden seçiyorsun, gerekli bilgiyi küçük bir kutuya yazıyorsun, sonuç da okunabilir bir pencerede açılıyor. Grafik oturumu yoksa (örneğin SSH ile bağlıysan) bunu söyleyip `--tui` kullanmanı öneriyor.

> **Ekran görüntüsü:** ![GUI ana menü](screenshots/gui-menu.png)
> **Ekran görüntüsü:** ![GUI sonuç penceresi](screenshots/gui-sonuc.png)

TUI ve GUI'deki menü maddeleri şunlar:

- En çok işlemci kullanan süreçler
- En çok bellek kullanan süreçler
- Süreci durdur / devam ettir / sonlandır
- Süreç önceliğini değiştir (sırayı gösterip soruyor)
- Ölçüm al
- Rapor üret
- Cron kaydı ekle / kaldır
- Süreç işlem geçmişi
- Geçmişi temizle (kutuyu boş bırakırsan hepsi, sayı yazarsan son o kadarı silinir)
- Yardım ve dosya konumları

Üç arayüzün de aynı menü listesinden ve aynı çalıştırıcı fonksiyondan beslenmesi sayesinde birine yeni bir işlem eklediğimde hepsinde görünüyor.

### Komut satırı (CLI)

Hiç pencere açmadan, parametrelerle:

```bash
./arac.sh --cpu                  # en çok işlemci kullananlar
./arac.sh --bellek               # en çok bellek kullananlar
./arac.sh --durdur 1234          # PID 1234'ü durdur
./arac.sh --devam 1234           # devam ettir
./arac.sh --sonlandir 1234 1235  # iki süreci birden sonlandır
./arac.sh --oncelik 1234         # sıradaki yerini göster
./arac.sh --oncelik 1234 2       # 2. sıraya almayı dene
./arac.sh --olc                  # bir ölçüm al
./arac.sh --izle 5 10            # 5 saniye arayla 10 ölçüm
./arac.sh --rapor                # özet rapor
./arac.sh --gecmis               # yapılan işlemler ve süreçlerin şu anki hâli
./arac.sh --gecmis-temizle 3     # son 3 kaydı sil
./arac.sh --cli                  # bir ölçüm alıp raporu basar (cron'un kullandığı kip)
```

> **Ekran görüntüsü:** ![CLI çıktısı](screenshots/cli-cpu.png)

Tüm seçenekler:

| Seçenek | Ne yapar |
|---|---|
| `--gui` | Grafik arayüzü açar |
| `--tui` | Terminal menüsünü açar |
| `--cli` | Arayüzsüz mod: bir ölçüm alır ve raporu yazdırır |
| `--cpu`, `--bellek` | En çok işlemci veya bellek kullanan süreçleri listeler |
| `--durdur`, `--devam`, `--sonlandir PID...` | Bir ya da birden fazla sürece işlem uygular |
| `--oncelik PID` | Sürecin öncelik sırasını ve önündekileri gösterir |
| `--oncelik PID SIRA` | Süreci istenen sıraya almaya çalışır |
| `--nice PID DEĞER` | Nice değerini doğrudan ayarlar (-20 ile 19) |
| `--gecmis` | İşlem geçmişini ve süreçlerin güncel durumunu gösterir |
| `--gecmis-temizle [N]` | Geçmişi siler (N yoksa hepsini, varsa son N kaydı) |
| `--olc` | Tek ölçüm alır, eşikleri kontrol eder |
| `--izle SANİYE KEZ` | Belirli aralıkla ölçüm alır |
| `--rapor` | Ölçümlerden özet rapor üretir |
| `--cron-ekle DAKİKA` | Raporu cron'a ekler |
| `--cron-kaldir` | Cron kaydını kaldırır |
| `--yardim` | Yardımı ve dosya konumlarını gösterir |

## Ayar dosyası

Eşik değerleri, dosya konumları gibi ayarlar kodun içinde değil `config/arac.conf` dosyasında duruyor:

```bash
CPU_ESIK=80          # CPU kullanımı bu yüzdeyi aşarsa uyarı
BELLEK_ESIK=80       # bellek için aynısı
DISK_ESIK=90         # disk için aynısı
DISK_YOLU="/"        # hangi diskin doluluğu ölçülsün
SATIR_SAYISI=10      # listelerde kaç süreç gösterilsin

LOG_DOSYASI="$HOME/arac.log"                  # işlem ve hata kayıtları
RAPOR_DOSYASI="$HOME/arac_olcum.csv"          # ölçümlerin CSV hâli
OZET_DOSYASI="$HOME/arac_rapor.txt"           # özet rapor
ISLEM_DOSYASI="$HOME/arac_islemler.txt"       # süreç işlem geçmişi
```

Dosya yoksa araç uyarı verip makul varsayılanlarla devam ediyor. Başka bir ayar dosyası kullanmak istersen:

```bash
ARAC_AYAR=/yol/baska.conf ./arac.sh --olc
```

> `RAPOR_DOSYASI` ile `OZET_DOSYASI` farklı dosyalar olmalı. Aynı dosyayı gösterirlerse rapor ölçüm verisini ezer.

## Cron ile otomatik çalıştırma

```bash
./arac.sh --cron-ekle 5    # her 5 dakikada bir
crontab -l                 # eklenen kaydı görmek için
./arac.sh --cron-kaldir    # kaydı kaldırmak için
```

Eklenen satır, aracın kendisini `--cli` kipinde çağırıyor. Her çalışmada bir ölçüm alıp `arac_olcum.csv` dosyasına yeni satır ekliyor, eşik aşılırsa log'a uyarı düşüyor ve raporu güncelliyor. Hiçbir pencere açılmıyor, sonucu dosyalardan okuyorsun. Kaydın sonunda aracın adı bir etiket olarak duruyor, kaldırırken yalnızca kendi kaydını siliyor, senin başka cron işlerine dokunmuyor.

> **Ekran görüntüsü:** ![crontab -l çıktısı](screenshots/cron.png)


## Proje yapısı

```
Pardus-Sistem-Araci/
├── arac.sh              # ana betik, tüm fonksiyonlar burada
├── config/
│   └── arac.conf        # ayar dosyası
├── screenshots/                # README'deki ekran görüntüleri
├── .gitattributes       # satır sonlarını LF'de tutar
├── .gitignore
└── README.md
```

## Test edilen ortam

- İşletim sistemi: Pardus 25.2 GNOME
- Geliştirme sırasında komut satırı kısmı WSL (Ubuntu) üzerinde de denendi
- Bash

## Bilinen sınırlar

- **Öncelik sırası kesin bir kuyruk değil.** Linux süreçleri nice değerine göre çalıştırıyor, numaralı bir sıra tutmuyor. Çoğu süreç aynı nice değerinde olduğu için istediğim sıra ile gerçek sıra bazen farklı çıkabiliyor. Araç bunu fark edip gerçek sırayı ve nedenini yazıyor.
- **Bir sürecin önceliğini yükseltmek (yukarı sıraya almak) root yetkisi ister.** Normal kullanıcı yalnızca aşağı sıralara alabilir. Araç bu durumda anlaşılır bir hata mesajı veriyor, `sudo` ile çalıştırınca yukarı da alınabiliyor.
- **Cron kaydı betiğin o anki yerini saklıyor.** Klasörü taşırsam önce `--cron-kaldir`, sonra yeniden `--cron-ekle` yapmam gerekiyor.
- **GUI için grafik oturumu gerekli.** Uzak bağlantıda ya da WSL'de grafik yoksa `--tui` ya da `--cli` kullanılabilir.
- **CPU yüzdesi iki türlü hesaplanıyor.** `--olc` rapordaki değer anlık ölçüm Yapıyor, `--cpu` listesindeki ise `ps`'in sürecin başladığından beri ortalamasıdır. İkisi birebir aynı çıkmayabilir.

## Tanıtım videosu

Kurulumu ve üç kipin kullanımını anlattığım video:

**[YouTube bağlantısı buraya eklenecek]**
