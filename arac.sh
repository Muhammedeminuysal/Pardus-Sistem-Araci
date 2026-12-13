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
    : "${SATIR_SAYISI:=10}"
    : "${LOG_DOSYASI:=$HOME/arac.log}"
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

  --yardim     Bu mesajı göster
EOF
}

ana_islem() {
    case "$1" in
        --yardim|-h) yardim_goster ;;
        --cpu)       surec_listele cpu "En çok işlemci kullanan süreçler" ;;
        --bellek)    surec_listele mem "En çok bellek kullanan süreçler" ;;
        --rapor)     echo "Rapor (yakında)" ;;
	"")          yardim_goster ;;
        *)           echo "Hata: bilinmeyen seçenek '$1'" >&2
                     yardim_goster
                     exit 1 ;;
    esac
}

ayarlari_yukle
ana_islem "$@"
