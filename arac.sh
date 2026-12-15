#!/usr/bin/env bash
# Süreç ve Kaynak İzleyici - Pardus
# Ayarları oku: önce ortam değişkeni, yoksa ayar dosyası, yoksa varsayılan
AYAR_DOSYASI="${ARAC_AYAR:-$(dirname "$0")/config/arac.conf}"

ayarlari_yukle() {
    if [ -f "$AYAR_DOSYASI" ]; then
        # shellcheck source=/dev/null
        source "$AYAR_DOSYASI"
    else
        echo "Uyarı: ayar dosyası bulunamadı, varsayılanlar kullanılıyor" >&2
    fi
    : "${CPU_ESIK:=80}"
    : "${BELLEK_ESIK:=80}"
    : "${DISK_ESIK:=90}"
    : "${DISK_YOLU:=/}"
    : "${RAPOR_DOSYASI:=$HOME/arac_olcum.csv}"
    : "${SATIR_SAYISI:=10}"
    : "${LOG_DOSYASI:=$HOME/arac.log}"
    : "${OZET_DOSYASI:=$HOME/arac_rapor.txt}"
}

log_yaz() {
    local seviye="$1"
    shift
    echo "$(date '+%Y-%m-%d %H:%M:%S') [$seviye] $*" >> "$LOG_DOSYASI"
}
# Süreçleri verilen sütuna göre sıralayıp ilk N tanesini listeler
# Kullanım: surec_listele <cpu|mem> "<başlık>"
surec_listele() {
    local sutun="$1"
    local baslik="$2"

    # Ayardan gelen değer sayı mı? (düzenli ifade ile kontrol)
    if ! [[ "$SATIR_SAYISI" =~ ^[0-9]+$ ]]; then
        echo "Hata: SATIR_SAYISI bir sayı olmalı (şu an: '$SATIR_SAYISI')" >&2
        log_yaz "HATA" "Geçersiz SATIR_SAYISI: $SATIR_SAYISI"
        return 1
    fi

    echo "=== $baslik (ilk $SATIR_SAYISI) ==="
    ps -eo pid,user,%cpu,%mem,comm --sort=-"%$sutun" \
        | head -n "$((SATIR_SAYISI + 1))" \
        | awk '{printf "%-8s %-12s %6s %6s  %s\n", $1, $2, $3, $4, $5}'

    log_yaz "BILGI" "$baslik listelendi"
}
# İşlemci kullanımı (%): /proc/stat'ı 1 saniye arayla iki kez okuyup farkı alır
cpu_kullanim() {
    local user nice system idle iowait irq softirq steal
    local toplam1 bos1 toplam2 bos2

    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
    toplam1=$((user + nice + system + idle + iowait + irq + softirq + steal))
    bos1=$((idle + iowait))

    sleep 1

    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
    toplam2=$((user + nice + system + idle + iowait + irq + softirq + steal))
    bos2=$((idle + iowait))

    local fark=$((toplam2 - toplam1))
    if [ "$fark" -le 0 ]; then
        echo 0
        return
    fi
    echo $(( (fark - (bos2 - bos1)) * 100 / fark ))
}

# Bellek kullanımı (%): toplam bellekten kullanılabilir olanı çıkarır
bellek_kullanim() {
    free | awk '/^Mem:/ {printf "%d", ($2 - $7) * 100 / $2}'
}

# Disk kullanımı (%): ayardaki yolun doluluk oranı
disk_kullanim() {
    local sonuc
    sonuc=$(df --output=pcent "$DISK_YOLU" 2>>"$LOG_DOSYASI" | tail -n 1 | tr -dc '0-9')

    if [ -z "$sonuc" ]; then
        echo "Hata: '$DISK_YOLU' için disk bilgisi alınamadı" >&2
        log_yaz "HATA" "df başarısız: $DISK_YOLU"
        return 1
    fi
    echo "$sonuc"
}
# Değer eşiği aşıyorsa uyarı verir ve loga yazar
esik_kontrol() {
    local ad="$1"
    local deger="$2"
    local esik="$3"

    if [ "$deger" -ge "$esik" ]; then
        echo "UYARI: $ad kullanımı %$deger (eşik: %$esik)" >&2
        log_yaz "UYARI" "$ad eşiği aşıldı: %$deger >= %$esik"
        return 1
    fi
    return 0
}

# Üç ölçümü alır, CSV dosyasına ekler, eşikleri kontrol eder
olcum_al() {
    local cpu bellek disk

    cpu=$(cpu_kullanim)
    bellek=$(bellek_kullanim)
    disk=$(disk_kullanim) || return 1

    if [ ! -f "$RAPOR_DOSYASI" ]; then
        echo "tarih,cpu_yuzde,bellek_yuzde,disk_yuzde" >> "$RAPOR_DOSYASI"
    fi
    echo "$(date '+%Y-%m-%d %H:%M:%S'),$cpu,$bellek,$disk" >> "$RAPOR_DOSYASI"

    echo "CPU: %$cpu | Bellek: %$bellek | Disk: %$disk"

    esik_kontrol "CPU" "$cpu" "$CPU_ESIK"
    esik_kontrol "Bellek" "$bellek" "$BELLEK_ESIK"
    esik_kontrol "Disk" "$disk" "$DISK_ESIK"

    log_yaz "BILGI" "Ölçüm alındı: cpu=$cpu bellek=$bellek disk=$disk"
}
# N saniye arayla M kez ölçüm alır
izle() {
    local aralik="${1:-5}"
    local tekrar="${2:-3}"

    if ! [[ "$aralik" =~ ^[1-9][0-9]*$ ]] || ! [[ "$tekrar" =~ ^[1-9][0-9]*$ ]]; then
        echo "Hata: aralık ve tekrar pozitif tam sayı olmalı" >&2
        return 1
    fi

    local i=1
    while [ "$i" -le "$tekrar" ]; do
        echo "--- Ölçüm $i/$tekrar ---"
        olcum_al
        if [ "$i" -lt "$tekrar" ]; then
            sleep "$aralik"
        fi
        i=$((i + 1))
    done
}
# PID geçerli mi, süreç var mı ve dokunulabilir mi kontrol eder
pid_dogrula() {
    local pid="$1"

    if ! [[ "$pid" =~ ^[0-9]+$ ]]; then
        echo "Hata: PID bir sayı olmalı (verilen: '$pid')" >&2
        return 1
    fi
    if [ "$pid" -le 1 ] || [ "$pid" -eq $$ ]; then
        echo "Hata: PID $pid üzerinde işlem yapılamaz" >&2
        return 1
    fi
    if ! kill -0 "$pid" 2>/dev/null; then
        echo "Hata: PID $pid bulunamadı ya da bu süreç için yetkin yok" >&2
        return 1
    fi
}

# Tek bir sürece sinyal gönderir: sonlandir, durdur veya devam
surec_islem() {
    local islem="$1"
    local pid="$2"
    local sinyal

    case "$islem" in
        sonlandir) sinyal="TERM" ;;
        durdur)    sinyal="STOP" ;;
        devam)     sinyal="CONT" ;;
        *) echo "Hata: bilinmeyen işlem '$islem'" >&2; return 1 ;;
    esac

    pid_dogrula "$pid" || return 1

    local ad
    ad=$(ps -p "$pid" -o comm=)

    if kill -"$sinyal" "$pid" 2>>"$LOG_DOSYASI"; then
        echo "Tamam: $ad (PID $pid) için '$islem' uygulandı"
        log_yaz "BILGI" "$islem uygulandı: $ad (PID $pid)"
    else
        echo "Hata: $ad (PID $pid) için '$islem' başarısız" >&2
        log_yaz "HATA" "$islem başarısız: $ad (PID $pid)"
        return 1
    fi
}

# Birden fazla PID'ye aynı işlemi uygular (dizi + döngü)
toplu_islem() {
    local islem="$1"
    shift
    local pidler=("$@")

    if [ "${#pidler[@]}" -eq 0 ]; then
        echo "Hata: en az bir PID vermelisin" >&2
        return 1
    fi

    local pid
    for pid in "${pidler[@]}"; do
        surec_islem "$islem" "$pid"
    done
}

# Sürecin öncelik (nice) değerini değiştirir: -20 (en yüksek) ... 19 (en düşük)
oncelik_degistir() {
    local pid="$1"
    local deger="$2"

    pid_dogrula "$pid" || return 1

    if ! [[ "$deger" =~ ^-?[0-9]+$ ]] || [ "$deger" -lt -20 ] || [ "$deger" -gt 19 ]; then
        echo "Hata: öncelik -20 ile 19 arasında bir sayı olmalı" >&2
        return 1
    fi
    if [ "$deger" -lt 0 ] && [ "$EUID" -ne 0 ]; then
        echo "Hata: negatif öncelik için root yetkisi gerekir (sudo ile çalıştır)" >&2
        return 1
    fi

    if renice -n "$deger" -p "$pid" >/dev/null 2>>"$LOG_DOSYASI"; then
        echo "Tamam: PID $pid önceliği $deger yapıldı"
        log_yaz "BILGI" "Öncelik değişti: PID $pid -> $deger"
    else
        echo "Hata: öncelik değiştirilemedi (PID $pid)" >&2
        log_yaz "HATA" "renice başarısız: PID $pid -> $deger"
        return 1
    fi
}
yardim_goster() {
    cat <<EOF
Kullanım: $0 [SEÇENEK]

Kipler:
  --gui        Grafik arayüz (Zenity/YAD)
  --tui        Terminal menüsü (whiptail)
  --cli        Arayüzsüz mod

CLI işlemleri:
  --cpu        En çok işlemci kullanan süreçler
  --bellek     En çok bellek kullanan süreçler
  --rapor      Ölçüm raporu üret
  --durdur PID...      Süreci durdurur
  --devam PID...       Durdurulan süreci devam ettirir
  --sonlandir PID...   Süreci sonlandırır
  --oncelik PID DEĞER  Önceliği değiştirir (-20..19)
  --olc        tek ölçüm
  --izle       SANİYE KEZ aralıklı ölçüm
  --yardim     Bu mesajı göster
EOF
}

ana_islem() {
    case "$1" in
        --yardim|-h) yardim_goster ;;
        --cpu)       surec_listele cpu "En çok işlemci kullanan süreçler" ;;
        --bellek)    surec_listele mem "En çok bellek kullanan süreçler" ;;
	--sonlandir) toplu_islem sonlandir "${@:2}" ;;
        --durdur)    toplu_islem durdur "${@:2}" ;;
        --devam)     toplu_islem devam "${@:2}" ;;
        --oncelik)   oncelik_degistir "$2" "$3" ;;
	--olc)	     olcum_al ;;
	--izle)	     izle "$2" "$3" ;;
        --rapor)     echo "Rapor (yakında)" ;;
	"")          yardim_goster ;;
        *)           echo "Hata: bilinmeyen seçenek '$1'" >&2
                     yardim_goster
                     exit 1 ;;
    esac
}

ayarlari_yukle
ana_islem "$@"
