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
    : "${ISLEM_DOSYASI:=$HOME/arac_islemler.txt}"
    if ! touch "$LOG_DOSYASI" 2>/dev/null; then
        echo "Hata: log dosyasına yazılamıyor: $LOG_DOSYASI" >&2
        exit 1
    fi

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
# CSV'deki ölçümleri özetler, ekrana basar ve dosyaya yazar
rapor_uret() {
    if [ ! -s "$RAPOR_DOSYASI" ]; then
        echo "Hata: ölçüm dosyası yok veya boş ($RAPOR_DOSYASI). Önce --olc çalıştır." >&2
        log_yaz "HATA" "Rapor için ölçüm dosyası bulunamadı"
        return 1
    fi

    {
        echo "===== Sistem Raporu: $(date '+%Y-%m-%d %H:%M:%S') ====="
        awk -F, -v ce="$CPU_ESIK" -v be="$BELLEK_ESIK" -v de="$DISK_ESIK" '
            NR > 1 && $2 ~ /^[0-9]+$/ {
                n++; c += $2; b += $3; d += $4
                if ($2 > cm) cm = $2
                if ($3 > bm) bm = $3
                if ($4 > dm) dm = $4
                if ($2 >= ce) cu++
                if ($3 >= be) bu++
                if ($4 >= de) du++
            }
            END {
                if (n == 0) { print "Geçerli ölçüm yok"; exit }
                printf "Ölçüm sayısı: %d\n", n
                printf "CPU    ortalama %.1f%%  en yüksek %d%%  eşik aşımı %d\n", c/n, cm, cu
                printf "Bellek ortalama %.1f%%  en yüksek %d%%  eşik aşımı %d\n", b/n, bm, bu
                printf "Disk   ortalama %.1f%%  en yüksek %d%%  eşik aşımı %d\n", d/n, dm, du
            }' "$RAPOR_DOSYASI"
        echo
        surec_listele cpu "En çok işlemci kullanan süreçler"
    } | tee "$OZET_DOSYASI"

    log_yaz "BILGI" "Rapor üretildi: $OZET_DOSYASI"
}

CRON_ETIKET="# pardus-sistem-araci"

# Raporu her N dakikada bir çalıştıracak cron kaydını ekler
cron_ekle() {
    local aralik="${1:-5}"

    if ! command -v crontab >/dev/null 2>&1; then
        echo "Hata: crontab bulunamadı (cron paketi kurulu değil)" >&2
        return 1
    fi
    if ! [[ "$aralik" =~ ^[0-9]+$ ]] || [ "$aralik" -lt 1 ] || [ "$aralik" -gt 59 ]; then
        echo "Hata: aralık 1 ile 59 dakika arasında olmalı" >&2
        return 1
    fi
    if crontab -l 2>/dev/null | grep -qF "$CRON_ETIKET"; then
        echo "Bilgi: cron kaydı zaten ekli, önce --cron-kaldir çalıştır" >&2
        return 1
    fi

    local betik
    betik=$(readlink -f "$0")

    if { crontab -l 2>/dev/null; echo "*/$aralik * * * * \"$betik\" --cli >> \"$LOG_DOSYASI\" 2>&1 $CRON_ETIKET"; } | crontab -; then
        echo "Tamam: her $aralik dakikada bir çalışacak şekilde cron'a eklendi"
        log_yaz "BILGI" "Cron kaydı eklendi: her $aralik dakika"
    else
        echo "Hata: cron kaydı eklenemedi" >&2
        log_yaz "HATA" "crontab yazılamadı"
        return 1
    fi
}

# Araca ait cron kaydını kaldırır, diğer kayıtlara dokunmaz
cron_kaldir() {
    if ! crontab -l 2>/dev/null | grep -qF "$CRON_ETIKET"; then
        echo "Bilgi: kaldırılacak bir cron kaydı yok"
        return 0
    fi

    local kalan
    kalan=$(crontab -l 2>/dev/null | grep -vF "$CRON_ETIKET")

    if [ -z "$kalan" ]; then
        crontab -r
    else
        echo "$kalan" | crontab -
    fi
    echo "Tamam: cron kaydı kaldırıldı"
    log_yaz "BILGI" "Cron kaydı kaldırıldı"
}

# Komutun hangi apt paketinden geldiğini söyler (bilinenler için)
paket_adi() {
    case "$1" in
        ps|free) echo "procps" ;;
        awk)     echo "gawk" ;;
        df)      echo "coreutils" ;;
        *)       echo "$1" ;;
    esac
}

# Verilen komutların kurulu olduğunu kontrol eder, eksik varsa kurulum önerir
bagimlilik_kontrol() {
    local eksik=()
    local paketler=()
    local komut

    for komut in "$@"; do
        if ! command -v "$komut" >/dev/null 2>&1; then
            eksik+=("$komut")
            paketler+=("$(paket_adi "$komut")")
        fi
    done

    if [ "${#eksik[@]}" -gt 0 ]; then
        echo "Hata: eksik bağımlılık: ${eksik[*]}" >&2
        echo "Kurmak için: sudo apt install ${paketler[*]}" >&2
        log_yaz "HATA" "Eksik bağımlılık: ${eksik[*]}"
        return 1
    fi
}

# Tüm kiplerin paylaştığı işlem listesi: "kod|başlık"
MENU=(
    "cpu|En çok işlemci kullanan süreçler"
    "bellek|En çok bellek kullanan süreçler"
    "durdur|Süreci durdur"
    "devam|Süreci devam ettir"
    "sonlandir|Süreci sonlandır"
    "oncelik|Süreç önceliğini değiştir"
    "olc|Ölçüm al"
    "rapor|Rapor üret"
    "cron-ekle|Cron kaydı ekle"
    "cron-kaldir|Cron kaydını kaldır"
    "gecmis|Süreç işlem geçmişi"
    "gecmis-temizle|Geçmişi temizle"
)


# CLI, TUI ve GUI'nin ortak kullandığı tek işlem çalıştırıcı
islem_calistir() {
    local kod="$1"
    shift

    case "$kod" in
        cpu)         surec_listele cpu "En çok işlemci kullanan süreçler" ;;
        bellek)      surec_listele mem "En çok bellek kullanan süreçler" ;;
        durdur|devam|sonlandir) toplu_islem "$kod" "$@" ;;
        oncelik)
            if [ -z "$2" ]; then
                oncelik_sirasi_goster "$1"
            else
                oncelik_sirala "$1" "$2"
            fi ;;
        nice)        oncelik_degistir "$1" "$2" ;;
        olc)         olcum_al ;;
        rapor)       rapor_uret ;;
        cron-ekle)   cron_ekle "$1" ;;
        cron-kaldir) cron_kaldir ;;
        gecmis)         islem_gecmisi ;;
        gecmis-temizle) gecmis_temizle "$1" ;;
        *)           echo "Hata: bilinmeyen işlem '$kod'" >&2; return 1 ;;
    esac
}

# Arayüz kipleri (içleri sonraki adımlarda yazılacak)
# whiptail ile tek satırlık girdi alır
tui_sor() {
    whiptail --title "Girdi" --inputbox "$1" 10 60 "$2" 3>&1 1>&2 2>&3
}

tui_menu() {
    local secenekler=()
    local satir kod girdi sonuc pid liste sira
    local arglar=()

    for satir in "${MENU[@]}"; do
        secenekler+=("${satir%%|*}" "${satir#*|}")
    done

    while true; do
        kod=$(whiptail --title "Süreç ve Kaynak İzleyici" \
            --menu "Bir işlem seç (Cancel: çıkış)" 22 70 12 \
            "${secenekler[@]}" 3>&1 1>&2 2>&3) || break

        arglar=()
        case "$kod" in
            durdur|devam|sonlandir)
                girdi=$(tui_sor "PID (birden fazlaysa boşlukla ayır):") || continue
                read -r -a arglar <<< "$girdi" ;;
            oncelik)
                pid=$(tui_sor "PID:") || continue
                liste=$(oncelik_sirasi_goster "$pid" 2>&1) || {
                    whiptail --title "Hata" --msgbox "$liste" 12 76
                    continue
                }
                whiptail --title "Öncelik sırası" --scrolltext --msgbox "$liste" 22 76
                sira=$(tui_sor "Kaçıncı sıraya alınsın? (1 = en yüksek öncelik)") || continue
                arglar=("$pid" "$sira") ;;
            cron-ekle)
                girdi=$(tui_sor "Kaç dakikada bir çalışsın? (1-59)" 5) || continue
                arglar=("$girdi") ;;
            gecmis-temizle)
                girdi=$(tui_sor "Son kaç kayıt silinsin? (boş bırakırsan hepsi silinir)") || continue
                arglar=("$girdi") ;;
        esac

        sonuc=$(islem_calistir "$kod" "${arglar[@]}" 2>&1)
        [ -z "$sonuc" ] && sonuc="(çıktı yok)"
        whiptail --title "Sonuç" --scrolltext --msgbox "$sonuc" 22 76
    done
}


# zenity ile tek satırlık girdi alır
gui_sor() {
    zenity --entry --title="Girdi" --text="$1" --entry-text="$2" 2>/dev/null
}

gui_menu() {
    if [ -z "$DISPLAY" ] && [ -z "$WAYLAND_DISPLAY" ]; then
        echo "Hata: grafik oturumu bulunamadı. Terminal menüsü için --tui kullanabilirsin." >&2
        log_yaz "HATA" "GUI başlatılamadı: grafik oturumu yok"
        return 1
    fi

    local secenekler=()
    local satir kod girdi sonuc pid liste sira
    local arglar=()

    for satir in "${MENU[@]}"; do
        secenekler+=("${satir%%|*}" "${satir#*|}")
    done

    while true; do
        kod=$(zenity --list --title="Süreç ve Kaynak İzleyici" \
            --text="Bir işlem seç" --column="Kod" --column="İşlem" \
            --hide-column=1 --print-column=1 --width=520 --height=420 \
            "${secenekler[@]}" 2>/dev/null) || break

        arglar=()
        case "$kod" in
            durdur|devam|sonlandir)
                girdi=$(gui_sor "PID (birden fazlaysa boşlukla ayır):") || continue
                read -r -a arglar <<< "$girdi" ;;
            oncelik)
                pid=$(gui_sor "PID:") || continue
                liste=$(oncelik_sirasi_goster "$pid" 2>&1) || {
                    printf '%s\n' "$liste" | zenity --text-info --title="Hata" \
                        --width=720 --height=200 2>/dev/null
                    continue
                }
                printf '%s\n' "$liste" | zenity --text-info --title="Öncelik sırası" \
                    --width=720 --height=460 --font=monospace 2>/dev/null
                sira=$(gui_sor "Kaçıncı sıraya alınsın? (1 = en yüksek öncelik)") || continue
                arglar=("$pid" "$sira") ;;
            cron-ekle)
                girdi=$(gui_sor "Kaç dakikada bir çalışsın? (1-59)" 5) || continue
                arglar=("$girdi") ;;
            gecmis-temizle)
                girdi=$(gui_sor "Son kaç kayıt silinsin? (boş bırakırsan hepsi silinir)") || continue
                arglar=("$girdi") ;;
        esac

        sonuc=$(islem_calistir "$kod" "${arglar[@]}" 2>&1)
        [ -z "$sonuc" ] && sonuc="(çıktı yok)"
        printf '%s\n' "$sonuc" | zenity --text-info --title="Sonuç" \
            --width=720 --height=460 --font=monospace 2>/dev/null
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
    if ! ps -p "$pid" >/dev/null 2>&1; then
        echo "Hata: PID $pid bulunamadı" >&2
        return 1
    fi

    local sahip_uid sahip_ad
    sahip_uid=$(ps -o uid= -p "$pid" | tr -d ' ')
    sahip_ad=$(ps -o user= -p "$pid")
    if [ "$sahip_uid" != "$EUID" ] && [ "$EUID" -ne 0 ]; then
        echo "Hata: PID $pid süreci '$sahip_ad' kullanıcısına ait, root yetkisi gerekir (sudo ile çalıştır)" >&2
        log_yaz "HATA" "Yetkisiz işlem denemesi: PID $pid ($sahip_ad)"
        return 1
    fi
}

# Süreç işlemini tarihle birlikte işlem dosyasına kaydeder (tarih|işlem|PID|ad)
islem_kaydet() {
    echo "$(date '+%Y-%m-%d %H:%M:%S')|$1|$2|$3" >> "$ISLEM_DOSYASI"
}

# Süreç hâlâ yaşıyor mu? (zombi süreç ölmüş sayılır)
surec_canli_mi() {
    local durum
    durum=$(ps -o stat= -p "$1" 2>/dev/null | cut -c1)
    [ -n "$durum" ] && [ "$durum" != "Z" ]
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

    if ! kill -"$sinyal" "$pid" 2>>"$LOG_DOSYASI"; then
        echo "Hata: $ad (PID $pid) için '$islem' başarısız" >&2
        log_yaz "HATA" "$islem başarısız: $ad (PID $pid)"
        return 1
    fi

    if [ "$islem" = "sonlandir" ]; then
        # Durdurulmuş süreç SIGTERM'i ancak devam edince işler; CONT bekleyen sinyalin işlenmesini sağlar
        kill -CONT "$pid" 2>/dev/null

        local deneme=0
        while surec_canli_mi "$pid" && [ "$deneme" -lt 10 ]; do
            sleep 0.2
            deneme=$((deneme + 1))
        done

        if surec_canli_mi "$pid"; then
            echo "Uyarı: $ad (PID $pid) sonlandırma isteğini aldı ama hâlâ çalışıyor (SIGTERM'i yok sayıyor olabilir)" >&2
            log_yaz "UYARI" "sonlandirma isteği sonrası hâlâ çalışıyor: $ad (PID $pid)"
        else
            echo "Tamam: $ad (PID $pid) sonlandırıldı"
            log_yaz "BILGI" "sonlandir uygulandı: $ad (PID $pid)"
        fi
    else
        echo "Tamam: $ad (PID $pid) için '$islem' uygulandı"
        log_yaz "BILGI" "$islem uygulandı: $ad (PID $pid)"
    fi

    islem_kaydet "$islem" "$pid" "$ad"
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

# Kayıtlı süreç işlemlerini ve süreçlerin şu anki durumunu gösterir
islem_gecmisi() {
    if [ ! -s "$ISLEM_DOSYASI" ]; then
        echo "Henüz kayıtlı süreç işlemi yok ($ISLEM_DOSYASI)"
        return 0
    fi

    declare -A son_islem son_ad
    local tarih islem pid ad durum stat
    local pidler=()

    echo "=== Yapılan işlemler ==="
    awk -F'|' '{printf "%s  %-10s PID %-7s %s\n", $1, $2, $3, $4}' "$ISLEM_DOSYASI"

    while IFS='|' read -r tarih islem pid ad; do
        son_islem[$pid]="$islem"
        son_ad[$pid]="$ad"
    done < "$ISLEM_DOSYASI"

    echo
    echo "=== Süreçlerin şu anki durumu ==="
    mapfile -t pidler < <(printf '%s\n' "${!son_islem[@]}" | sort -n)

    for pid in "${pidler[@]}"; do
        stat=$(ps -o stat= -p "$pid" 2>/dev/null | cut -c1)
        case "$stat" in
            ""|Z)
                if [ "${son_islem[$pid]}" = "sonlandir" ]; then
                    durum="sonlandırıldı (süreç artık yok)"
                else
                    durum="sona erdi"
                fi ;;
            T)
                if [ "${son_islem[$pid]}" = "sonlandir" ]; then
                    durum="sonlandırma gönderildi ama süreç hâlâ durmuş"
                else
                    durum="durdurulmuş durumda"
                fi ;;
            *)
                if [ "${son_islem[$pid]}" = "sonlandir" ]; then
                    durum="sonlandırma gönderildi, hâlâ çalışıyor"
                else
                    durum="çalışıyor"
                fi ;;
        esac
        printf 'PID %-7s %-15s son işlem: %-10s şu an: %s\n' \
            "$pid" "${son_ad[$pid]}" "${son_islem[$pid]}" "$durum"
    done
}

# Geçmişi temizler: adet verilmezse hepsini, verilirse son N kaydı siler
gecmis_temizle() {
    local adet="$1"
    local toplam

    if [ ! -s "$ISLEM_DOSYASI" ]; then
        echo "Temizlenecek kayıt yok ($ISLEM_DOSYASI)"
        return 0
    fi
    toplam=$(wc -l < "$ISLEM_DOSYASI")

    if [ -z "$adet" ] || [ "$adet" -ge "$toplam" ] 2>/dev/null; then
        : > "$ISLEM_DOSYASI"
        echo "Tüm geçmiş temizlendi ($toplam kayıt silindi)"
        log_yaz "BILGI" "Geçmiş temizlendi: $toplam kayıt"
        return 0
    fi

    if ! [[ "$adet" =~ ^[1-9][0-9]*$ ]]; then
        echo "Hata: silinecek kayıt sayısı pozitif bir tam sayı olmalı (verilen: '$adet')" >&2
        return 1
    fi

    if head -n "$((toplam - adet))" "$ISLEM_DOSYASI" > "$ISLEM_DOSYASI.tmp" \
        && mv "$ISLEM_DOSYASI.tmp" "$ISLEM_DOSYASI"; then
        echo "Son $adet kayıt silindi ($((toplam - adet)) kayıt kaldı)"
        log_yaz "BILGI" "Geçmişten son $adet kayıt silindi"
    else
        echo "Hata: geçmiş dosyası güncellenemedi" >&2
        log_yaz "HATA" "Geçmiş temizlenemedi: $ISLEM_DOSYASI"
        return 1
    fi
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
# Süreçleri öncelik sırasına dizer: nice değeri küçük olan önce, eşitse CPU kullanımı yüksek olan önce.
# Yalnızca bu kullanıcının süreçleri (root ise tümü) listelenir; çekirdek iş parçacıkları ve aracın kendi süreçleri sayılmaz.
# Çıktı satırı: PID NICE CPU KOMUT
oncelik_siralamasi() {
    local kapsam=(-e)
    if [ "$EUID" -ne 0 ]; then
        kapsam=(-u "$EUID")
    fi

    ps "${kapsam[@]}" -o pid=,ppid=,ni=,pcpu=,comm= --sort=ni,-pcpu,pid \
        | awk -v ben="$$" '
            { pid[NR] = $1; ppid[NR] = $2; ni[NR] = $3; cpu[NR] = $4; kom[NR] = $5 }
            END {
                bizim[ben] = 1
                for (tur = 0; tur < 4; tur++)
                    for (i = 1; i <= NR; i++)
                        if (ppid[i] in bizim) bizim[pid[i]] = 1
                for (i = 1; i <= NR; i++)
                    if (!(pid[i] in bizim) && pid[i] != 2 && ppid[i] != 2 && ni[i] ~ /^-?[0-9]+$/)
                        print pid[i], ni[i], cpu[i], kom[i]
            }'
}

# PID'nin öncelik sırasındaki yerini ve önündeki süreçleri gösterir
oncelik_sirasi_goster() {
    local pid="$1"

    pid_dogrula "$pid" || return 1

    local liste toplam sira bas son
    liste=$(oncelik_siralamasi)
    toplam=$(printf '%s\n' "$liste" | wc -l)
    sira=$(printf '%s\n' "$liste" | awk -v p="$pid" '$1 == p {print NR; exit}')

    if [ -z "$sira" ]; then
        echo "Hata: PID $pid öncelik sıralamasında bulunamadı" >&2
        return 1
    fi

    bas=$((sira - SATIR_SAYISI))
    if [ "$bas" -lt 1 ]; then
        bas=1
    fi
    son=$((sira + 2))

    echo "PID $pid şu an $toplam süreç içinde $sira. sırada (1 = en yüksek öncelik)"
    echo "Sıra: nice değeri küçük olan önce, eşitse CPU'yu çok kullanan önce gelir."
    echo
    printf '%-6s %-8s %-6s %-6s %s\n' "SIRA" "PID" "NICE" "CPU%" "KOMUT"
    printf '%s\n' "$liste" | awk -v b="$bas" -v s="$son" -v p="$pid" '
        NR >= b && NR <= s {
            isaret = ($1 == p) ? "   <<< SEÇİLEN SÜREÇ" : ""
            printf "%-6d %-8s %-6s %-6s %s%s\n", NR, $1, $2, $3, $4, isaret
        }'
}

# PID'yi istenen öncelik sırasına almaya çalışır (1 = en yüksek öncelik)
oncelik_sirala() {
    local pid="$1"
    local hedef="$2"

    pid_dogrula "$pid" || return 1

    local liste toplam sira ni_simdi ni_komsu ni_yeni yeni_sira
    liste=$(oncelik_siralamasi)
    toplam=$(printf '%s\n' "$liste" | wc -l)
    sira=$(printf '%s\n' "$liste" | awk -v p="$pid" '$1 == p {print NR; exit}')

    if [ -z "$sira" ]; then
        echo "Hata: PID $pid öncelik sıralamasında bulunamadı" >&2
        return 1
    fi
    if ! [[ "$hedef" =~ ^[1-9][0-9]*$ ]] || [ "$hedef" -gt "$toplam" ]; then
        echo "Hata: sıra 1 ile $toplam arasında bir sayı olmalı (verilen: '$hedef')" >&2
        return 1
    fi
    if [ "$hedef" -eq "$sira" ]; then
        echo "Bilgi: PID $pid zaten $sira. sırada, değişiklik yapılmadı"
        return 0
    fi

    ni_simdi=$(printf '%s\n' "$liste" | awk -v k="$sira" 'NR == k {print $2}')
    ni_komsu=$(printf '%s\n' "$liste" | awk -v k="$hedef" 'NR == k {print $2}')

    # Hedef sıradaki sürecin hemen önüne (yukarı) veya hemen arkasına (aşağı) geçecek nice değeri
    if [ "$hedef" -lt "$sira" ]; then
        ni_yeni=$((ni_komsu - 1))
    else
        ni_yeni=$((ni_komsu + 1))
    fi
    if [ "$ni_yeni" -lt -20 ]; then
        ni_yeni=-20
    fi
    if [ "$ni_yeni" -gt 19 ]; then
        ni_yeni=19
    fi

    if [ "$ni_yeni" -lt "$ni_simdi" ] && [ "$EUID" -ne 0 ]; then
        echo "Hata: süreci daha yukarı sıraya almak root yetkisi gerektirir (sudo ile çalıştır). Aşağı sıralara alabilirsin." >&2
        log_yaz "HATA" "Yetkisiz öncelik yükseltme denemesi: PID $pid -> sıra $hedef"
        return 1
    fi

    oncelik_degistir "$pid" "$ni_yeni" || return 1

    yeni_sira=$(oncelik_siralamasi | awk -v p="$pid" '$1 == p {print NR; exit}')
    echo "PID $pid şimdi $yeni_sira. sırada (istenen: $hedef.)"
    if [ "$yeni_sira" != "$hedef" ]; then
        echo "Not: aynı nice değerindeki süreçler CPU kullanımına göre sıralandığı için sıra tam tutmayabilir."
    fi
    log_yaz "BILGI" "Sıra değişti: PID $pid, $sira. -> $yeni_sira. (istenen $hedef.)"
}

# Kullanım bilgisini ve dosya konumlarını gösterir
yardim_goster() {
    cat <<EOF
Süreç ve Kaynak İzleyici

Kullanım: $0 SEÇENEK [PARAMETRELER]

Arayüz kipleri:
  --gui                  Grafik arayüz (Zenity)
  --tui                  Terminal menüsü (whiptail)
  --cli                  Arayüzsüz mod: bir ölçüm alır ve raporu basar

Listeleme:
  --cpu                  En çok işlemci kullanan süreçler
  --bellek               En çok bellek kullanan süreçler

Süreç kontrolü:
  --durdur PID...        Süreçleri durdurur
  --devam PID...         Durdurulan süreçleri devam ettirir
  --sonlandir PID...     Süreçleri sonlandırır (durdurulmuş olsa bile)
  --oncelik PID          Sürecin öncelik sırasını ve önündeki süreçleri gösterir
  --oncelik PID SIRA     Süreci istenen sıraya alır (1 = en yüksek öncelik)
  --nice PID DEĞER       Nice değerini doğrudan ayarlar (-20 ile 19)

Süreç işlem geçmişi:
  --gecmis               Yapılan işlemleri ve süreçlerin şu anki durumunu gösterir
  --gecmis-temizle [N]   Geçmişi temizler (N verilmezse hepsi, verilirse son N kayıt)

Ölçüm ve rapor:
  --olc                  Tek ölçüm alır, eşik kontrolü yapar
  --izle SANİYE KEZ      Aralıklı ölçüm alır
  --rapor                Ölçümleri özetleyen rapor üretir

Zamanlama:
  --cron-ekle DAKİKA     Raporu cron'a ekler
  --cron-kaldir          Cron kaydını kaldırır

  --yardim               Bu mesajı gösterir

Dosyalar:
  Ayar dosyası        $AYAR_DOSYASI
  Log dosyası         $LOG_DOSYASI
  Ölçümler (CSV)      $RAPOR_DOSYASI
  Özet rapor (TXT)    $OZET_DOSYASI
  İşlem kaydı         $ISLEM_DOSYASI

Eşik değerleri:
  CPU %$CPU_ESIK   Bellek %$BELLEK_ESIK   Disk %$DISK_ESIK
EOF
}

ana_islem() {
    # Yardım dışındaki her işlemden önce temel araçlar kontrol edilir
    case "$1" in
        --yardim|-h|"") ;;
        *) bagimlilik_kontrol ps awk free df || exit 1 ;;
    esac

    case "$1" in
        --yardim|-h)   yardim_goster ;;
        --gui)         bagimlilik_kontrol zenity && gui_menu ;;
        --tui)         bagimlilik_kontrol whiptail && tui_menu ;;
        --cpu)         islem_calistir cpu ;;
        --bellek)      islem_calistir bellek ;;
        --sonlandir)   islem_calistir sonlandir "${@:2}" ;;
        --durdur)      islem_calistir durdur "${@:2}" ;;
        --devam)       islem_calistir devam "${@:2}" ;;
        --oncelik)     islem_calistir oncelik "$2" "$3" ;;
        --nice)        islem_calistir nice "$2" "$3" ;;
        --olc)         islem_calistir olc ;;
        --rapor)       islem_calistir rapor ;;
        --cron-ekle)   islem_calistir cron-ekle "$2" ;;
        --cron-kaldir) islem_calistir cron-kaldir ;;
	--izle)        izle "$2" "$3" ;;
	--cli)         olcum_al && rapor_uret ;;
        --gecmis)      islem_calistir gecmis ;;
        --gecmis-temizle) islem_calistir gecmis-temizle "$2" ;;
        "")            yardim_goster ;;
        *)             echo "Hata: bilinmeyen seçenek '$1'" >&2
                       yardim_goster
                       exit 1 ;;
    esac
}

ayarlari_yukle
ana_islem "$@"
