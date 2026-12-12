#!/usr/bin/env bash
# Süreç ve Kaynak İzleyici - Pardus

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
        --cpu)       echo "CPU listesi (yakında)" ;;
        --bellek)    echo "Bellek listesi (yakında)" ;;
        --rapor)     echo "Rapor (yakında)" ;;
        "")          yardim_goster ;;
        *)           echo "Hata: bilinmeyen seçenek '$1'" >&2
                     yardim_goster
                     exit 1 ;;
    esac
}

ana_islem "$@"
