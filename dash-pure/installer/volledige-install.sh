#!/bin/bash

set -u

BACKUP="${1:?back-upmap ontbreekt}"
GSI="${2:?GSI-image ontbreekt}"
PRELOADER="${3:-}"

PROJ="${DASH_PROJ:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
H="$PROJ/container/herstel"
MTK="${MTKCLIENT:-$HOME/mtkclient}"
MTKPY="$MTK/.venv/bin/python"; [ -x "$MTKPY" ] || MTKPY="$(command -v python3)"
IFACE="${IFACE:-en9}"
DEV="${DASH_DEV:-10.0.0.1}"; HOSTIP=10.0.0.2; SHPORT=2323
BOOT="$PROJ/build/boot-pure.img.recovery"
PARDAL_LINUX="${PARDAL_LINUX:-}"
PARDAL_LINUX_MB="${PARDAL_LINUX_MB:-2048}"
NINHO_SCHIJF_MB=24576
export NINHO_LANG="${NINHO_LANG:-nl}"
LOGO_TOOL="$PROJ/tools/logo/mk_pardal_logo.py"

if [ -t 1 ]; then
  O=$'\033[38;5;208m'; GR=$'\033[38;5;46m'; RD=$'\033[38;5;196m'; GL=$'\033[38;5;220m'
  DIM=$'\033[38;5;245m'; B=$'\033[1m'; X=$'\033[0m'
else
  O=; GR=; RD=; GL=; DIM=; B=; X=
fi
BREED=46

banner(){
  printf '%s' "$O$B"
  cat <<'EOF'
   ╔══════════════════════════════════════════════════════╗
   ║   ██████╗  █████╗ ██████╗ ██████╗  █████╗ ██╗         ║
   ║   ██╔══██╗██╔══██╗██╔══██╗██╔══██╗██╔══██╗██║         ║
   ║   ██████╔╝███████║██████╔╝██║  ██║███████║██║         ║
   ║   ██╔═══╝ ██╔══██║██╔══██╗██║  ██║██╔══██║██║         ║
   ║   ██║     ██║  ██║██║  ██║██████╔╝██║  ██║███████╗    ║
   ║   ╚═╝     ╚═╝  ╚═╝╚═╝  ╚═╝╚═════╝ ╚═╝  ╚═╝╚══════╝    ║
   ║             D A S H - P U R E   ·   i n s t a l l     ║
   ╚══════════════════════════════════════════════════════╝
EOF
  printf '%s' "$X"
}
prompt(){ printf '%s\n' "${DIM}   pardal@dash${X}:${O}~${X}${DIM}\$${X} ${B}$*${X}"; }
sectie(){ printf '\n%s\n' "${O}${B}   ┏━━ $* ${X}"; }
ok(){    printf '     %s✓%s %s\n' "$GR" "$X" "$*"; }
bezig(){ printf '     %s▸%s %s\n' "$GL" "$X" "$*"; }
info(){  printf '     %s│%s %s\n' "$DIM" "$X" "${DIM}$*${X}"; }
stop(){  printf '\n     %s✗ STOP: %s%s\n' "$RD" "$*" "$X"; exit 1; }

balk(){
  local pct="$1" msg="$2" vol=$(( $1 * BREED / 100 )) i vul="" leeg=""
  i=0; while [ $i -lt "$vol" ]; do vul="${vul}█"; i=$((i+1)); done
  while [ $i -lt $BREED ]; do leeg="${leeg}░"; i=$((i+1)); done
  printf '\n   %s⟦%s%s%s%s⟧%s %s%3d%%%s  %s%s%s\n' \
    "$B" "$O$vul$X" "$DIM" "$leeg" "$X$B" "$X" "$B" "$pct" "$X" "$O$B" "$msg" "$X"
}

clear 2>/dev/null; echo; banner; echo

balk 2 "Controle vooraf"
prompt "check back-up, GSI, boot-image, mtkclient"
[ -f "$MTK/mtk.py" ]            || stop "mtkclient niet gevonden in $MTK"
[ -f "$BOOT" ]                 || stop "boot-image ontbreekt: $BOOT"
[ -f "$BACKUP/para.img" ]      || stop "para.img ontbreekt in de back-up (draai eerst: backup)"
[ -f "$BACKUP/logo.img" ]      || stop "logo.img ontbreekt in de back-up"
[ -f "$BACKUP/boot_a.img" ]    || stop "boot_a.img ontbreekt in de back-up (nodig voor de AVB-voettekst)"
[ -f "$GSI" ]                 || stop "GSI-image niet gevonden: $GSI"
[ -f "$BACKUP/MANIFEST.sha256" ] || stop "geen MANIFEST.sha256 — back-up niet geverifieerd"
command -v python3 >/dev/null  || stop "python3 ontbreekt"
ok "back-up, GSI, boot-image en mtkclient aanwezig"
NT="$(python3 "$PROJ/installer/ninho_koppeling.py")" || stop "Ninho niet beschikbaar (zie de melding hierboven)"
ok "Ninho: $NT"
[ -d /opt/homebrew/opt/e2fsprogs/sbin ] && PATH="/opt/homebrew/opt/e2fsprogs/sbin:$PATH"

PLARG=(); [ -n "$PRELOADER" ] && { [ -f "$PRELOADER" ] || stop "preloader niet gevonden: $PRELOADER"; PLARG=(--preloader "$PRELOADER"); }

echo
info "Dit SCHRIJFT straks:  Fase 1 (BROM) boot_a(Ninho)·para·logo·userdata<-GSI"
info "                      Fase 2 (shell) autostart-pakket op p53${PARDAL_LINUX:+ · Linux op ${NINHO_SCHIJF_MB} MB}"
info "Modem-/identiteitspartities en de eSIM blijven onaangeroerd."
printf '\n   %s➜%s Typ %sJA%s om door te gaan: ' "$O$B" "$X" "$B" "$X"; read -r A
[ "$A" = "JA" ] || stop "afgebroken"

balk 8 "Fase 1 · bronbestanden klaarzetten"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$BACKUP/para.img" "$WORK/para-bcb.img"
dd if=/dev/zero of="$WORK/para-bcb.img" bs=1 count=2048 conv=notrunc 2>/dev/null
ok "para: eerste 2 KB (BCB) genuld, rest exact uit je back-up"
python3 "$LOGO_TOOL" "$BACKUP/logo.img" "$WORK/pardal-logo.img" "$WORK/logo-preview.png" \
  || stop "logo bouwen mislukt (PIL/Helvetica nodig)"
[ "$(wc -c <"$WORK/pardal-logo.img")" = "$(wc -c <"$BACKUP/logo.img")" ] \
  || stop "logo-image niet exact even groot — niet flashen"
ok "Pardal-logo opgebouwd uit je eigen logo-partitie"

BB="$(python3 "$NT" download busybox --uit "$WORK")" || stop "busybox downloaden mislukt"
ok "busybox (arm64, checksum gecontroleerd)"
MODUS=eigen-zonder-linux; [ -n "$PARDAL_LINUX" ] && MODUS=eigen-menu
BOOT_MB=$(( $(wc -c <"$BACKUP/boot_a.img") >> 20 ))
python3 "$NT" build-boot --bron "$BOOT" --avb-bron "$BACKUP/boot_a.img" --busybox "$BB" --profiel dash01 \
  --modus "$MODUS" --standaard origineel --partitie-mb "$BOOT_MB" --uit "$WORK/boot-ninho.img" \
  || stop "Ninho-boot bouwen mislukt — niets geschreven"
ok "Ninho-boot gebouwd (DASH-PURE-kernel + Ninho, AVB-voettekst uit je back-up)"

if [ -n "$PARDAL_LINUX" ]; then
  ROOTFS="$PARDAL_LINUX"
  if [ "$ROOTFS" = alpine ]; then
    ROOTFS="$(python3 "$NT" download alpine --uit "$WORK")" || stop "Alpine downloaden mislukt"
    ok "Alpine Linux (checksum gecontroleerd)"
  fi
  [ -f "$ROOTFS" ] || stop "Linux-rootfs niet gevonden: $ROOTFS"
  python3 "$NT" build-linux --bron "$ROOTFS" --busybox "$BB" --extra-mb "$PARDAL_LINUX_MB" --uit "$WORK/linux.ext4" \
    || stop "Linux-image bouwen mislukt — niets geschreven"
  python3 "$NT" disk --linux "$WORK/linux.ext4" --uit "$WORK/ninho-schijf.img" >/dev/null \
    || stop "Ninho-schijf bouwen mislukt — niets geschreven"
  ok "Linux klaar ($(( $(wc -c <"$WORK/ninho-schijf.img") >> 20 )) MB), komt in fase 2 op ${NINHO_SCHIJF_MB} MB"
fi

balk 15 "Fase 1 · schrijven via BROM  (boot_a(Ninho) · para · logo · GSI)"
sectie "ZET DE DASH IN BROM (USB mag blijven zitten)"
info "houd  rood + blauw + power  ingedrukt tot het scherm zwart wordt,"
info "laat power los en houd  rood + blauw  nog ~10 s vast."
info "De GSI (~2,6 GB) gaat mee; dit duurt een paar minuten (zie mtkclient)."
prompt "mtk.py w boot_a,para,logo,userdata ..."
( cd "$MTK" && "$MTKPY" mtk.py w boot_a,para,logo,userdata \
    "$WORK/boot-ninho.img,$WORK/para-bcb.img,$WORK/pardal-logo.img,$GSI" ${PLARG[@]+"${PLARG[@]}"} ) \
  || stop "BROM-schrijven mislukt — niets kapot (BROM herstelt altijd). Probeer opnieuw."
ok "boot_a (Ninho) + para + logo + GSI(userdata) geschreven"

balk 55 "Koude start · wachten tot DASH-PURE opkomt"
sectie "KOUDE START"
info "Zet de DASH uit en weer aan (USB-C aangesloten laten)."
info "Je ziet het Pardal-logo en kort Ninho; zonder autostart-pakket toont Ninho het herstelscherm."
info "Het USB-kanaal komt op ($DEV:$SHPORT)."

net(){ ifconfig "$IFACE" 2>/dev/null | grep -q "inet $HOSTIP" || sudo -n ifconfig "$IFACE" "$HOSTIP" netmask 255.255.255.0 up 2>/dev/null; }
wait_net(){ for _ in $(seq 1 90); do net; ping -c1 -t2 "$DEV" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }
cmd(){ printf '%s\n' "$1" | nc -w 30 "$DEV" "$SHPORT" 2>/dev/null; }

bezig "wachten op $DEV (max ~3 min) ..."
wait_net || stop "geen contact met $DEV op interface $IFACE.
       - Staat de DASH aan en via USB verbonden?
       - Andere interface? Draai met:  IFACE=enX ./volledige-install.sh ...
       - Interface opzetten vereist sudo (ifconfig $IFACE $HOSTIP)."
ok "contact met DASH-PURE"
cmd "touch /tmp/flashmodus" >/dev/null 2>&1

balk 62 "Fase 2 · GSI op p53 verifiëren"
MNT="$(cmd "mkdir -p /mnt-gsi; umount /mnt-gsi 2>/dev/null; mount -t ext4 -o ro /dev/mmcblk0p53 /mnt-gsi 2>/dev/null && [ -f /mnt-gsi/system/bin/vold ] && echo GSI-OK; umount /mnt-gsi 2>/dev/null")"
echo "$MNT" | grep -q GSI-OK || stop "GSI-verificatie mislukt (p53 mount of /system/bin/vold ontbreekt)"
ok "GSI op p53 geverifieerd (ext4 + /system/bin/vold)"

balk 70 "Fase 2 · container opzetten  (scripts · libs · Pardal-APK · patches)"
prompt "resetup.sh"
IFACE="$IFACE" bash "$H/resetup.sh" || stop "resetup.sh mislukt"
ok "container opgezet"

balk 88 "Fase 2 · autostart blijvend wegschrijven naar p53"
prompt "persist.sh"
IFACE="$IFACE" bash "$H/persist.sh" || stop "persist.sh mislukt"
ok "autostart-pakket geschreven en geverifieerd"

if [ -n "$PARDAL_LINUX" ]; then
  balk 94 "Fase 2 · Linux op de Ninho-schijf (${NINHO_SCHIJF_MB} MB op userdata)"
  SCH="$WORK/ninho-schijf.img"; LEN=$(wc -c <"$SCH" | tr -d ' '); MD5=$(md5 -q "$SCH" 2>/dev/null || md5sum "$SCH" | cut -d' ' -f1)
  WWW="$(mktemp -d)"; ln -s "$SCH" "$WWW/s"
  ( cd "$WWW" && exec python3 -m http.server 8765 --bind "$HOSTIP" ) >/dev/null 2>&1 & HP=$!; sleep 1
  GOT="$(printf '%s\n' "wget -q -O - http://$HOSTIP:8765/s | dd of=/dev/mmcblk0p53 bs=1M seek=$NINHO_SCHIJF_MB conv=fsync 2>/dev/null; sync; dd if=/dev/mmcblk0p53 bs=1M skip=$NINHO_SCHIJF_MB count=$(( (LEN + 1048575) / 1048576 )) 2>/dev/null | head -c $LEN | md5sum" \
        | nc -w 900 "$DEV" "$SHPORT" 2>/dev/null | awk '{print $1}')"
  kill $HP 2>/dev/null; rm -rf "$WWW"
  [ "$GOT" = "$MD5" ] || stop "Linux-schijf niet goed geschreven (md5 $GOT) — Pardal werkt wel, Linux niet"
  ok "Linux geschreven en geverifieerd"
fi

balk 100 "KLAAR"
cat <<EOF

   ${O}${B}╭──────────────────────────────────────────────────────╮${X}
   ${O}${B}│${X}  ${GR}${B}✓  DASH-PURE + Pardal geïnstalleerd${X}                   ${O}${B}│${X}
   ${O}${B}├──────────────────────────────────────────────────────┤${X}
   ${O}${B}│${X}  ${GR}✓${X} Pardal + launcher  ${DIM}(naam: Pardal-Dash)${X}             ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} Ninho-menu  ${DIM}(tik bij opstarten: Linux, herstel)${X}    ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} USB-C laden  ${DIM}én laden via de pogo-pins${X}            ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} Blijvende opslag  ${DIM}(instellingen · wifi · kaart)${X}    ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} Wifi  ${DIM}één keer instellen → blijft + herverbindt${X}   ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} Bluetooth standaard aan                            ${O}${B}│${X}
   ${O}${B}│${X}  ${GR}✓${X} Eigen eSIM/modem onaangeroerd                      ${O}${B}│${X}
   ${O}${B}╰──────────────────────────────────────────────────────╯${X}

   ${O}${B}┏━━ BELANGRIJK — DOE NU EEN KOUDE START${X}
     ${GL}①${X} Zet de DASH ${B}helemaal uit en weer aan${X} ${DIM}(normaal opstarten)${X}
        ${DIM}→ pas dán laadt de laad-driver + stroomwachter en start Pardal echt${X}
     ${GL}②${X} ${B}Wifi:${X} verbind één keer via Instellingen ${DIM}(blijft daarna bewaard)${X}
     ${GL}③${X} ${B}USB-laden:${X} oplader erin; laadt 'ie niet → kabel even los + vast
     ${GL}④${X} ${B}Dock/pogo-laden:${X} werkt na de koude start

   ${DIM}Terug naar fabriek:${X} python3 dash_installer.py restore "$BACKUP"
EOF
