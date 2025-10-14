#!/bin/bash

# Debian Upgrade Script (läuft INNERHALB des Containers)
# Upgrades Debian 11 -> 12 -> 13
# Usage: ./debian-upgrade.sh

set -e

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

# Prüfe ob als root ausgeführt
if [ "$EUID" -ne 0 ]; then
    log_error "Bitte als root ausführen (sudo ./debian-upgrade.sh)"
    exit 1
fi

# Funktion: Debian Version prüfen
get_debian_version() {
    if [ -f /etc/debian_version ]; then
        cat /etc/debian_version | cut -d'.' -f1
    else
        echo "unknown"
    fi
}

# Funktion: Codename ermitteln
get_codename() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        echo "$VERSION_CODENAME"
    else
        echo "unknown"
    fi
}

# Funktion: Sources.list sichern
backup_sources() {
    local backup_name="sources.list.backup-$(date +%Y%m%d-%H%M%S)"
    log_info "Sichere sources.list nach /etc/apt/${backup_name}"
    cp /etc/apt/sources.list "/etc/apt/${backup_name}"
}

# Funktion: Sources.list aktualisieren
update_sources() {
    local codename=$1
    log_info "Aktualisiere /etc/apt/sources.list für $codename"
    
    cat > /etc/apt/sources.list << EOF
deb http://deb.debian.org/debian ${codename} main contrib non-free non-free-firmware
deb http://deb.debian.org/debian ${codename}-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security ${codename}-security main contrib non-free non-free-firmware
EOF
    
    log_info "Neue sources.list erstellt"
}

# Funktion: Upgrade durchführen
perform_upgrade() {
    local target_version=$1
    local codename=$2
    
    log_info "=========================================="
    log_info "UPGRADE AUF DEBIAN $target_version ($codename)"
    log_info "=========================================="
    
    # Sources aktualisieren
    backup_sources
    update_sources "$codename"
    
    # APT Cache aktualisieren
    log_step "1/5 - Aktualisiere Paketlisten..."
    apt-get update
    
    # Minimal-Upgrade
    log_step "2/5 - Führe apt upgrade durch..."
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"
    
    # Dist-Upgrade
    log_step "3/5 - Führe apt dist-upgrade durch (kann länger dauern)..."
    DEBIAN_FRONTEND=noninteractive apt-get dist-upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"
    
    # Aufräumen
    log_step "4/5 - Entferne nicht mehr benötigte Pakete..."
    DEBIAN_FRONTEND=noninteractive apt-get autoremove -y
    
    log_step "5/5 - Bereinige Paket-Cache..."
    apt-get autoclean -y
    
    log_info "Upgrade auf Debian $target_version abgeschlossen!"
    echo ""
}

# Banner
echo ""
echo "================================================"
echo "  Debian Upgrade Script"
echo "  11 (Bullseye) -> 12 (Bookworm) -> 13 (Trixie)"
echo "================================================"
echo ""

# Aktuelle Version ermitteln
CURRENT_VERSION=$(get_debian_version)
CURRENT_CODENAME=$(get_codename)

log_info "Aktuelle Version: Debian $CURRENT_VERSION ($CURRENT_CODENAME)"
echo ""

# Prüfe Startversion
if [ "$CURRENT_VERSION" != "11" ]; then
    log_error "Dieses System läuft nicht auf Debian 11!"
    log_error "Erkannte Version: Debian $CURRENT_VERSION ($CURRENT_CODENAME)"
    log_error "Dieses Script ist nur für Upgrades von Debian 11 vorgesehen"
    exit 1
fi

# Warnhinweise
log_warn "WICHTIGE HINWEISE:"
echo "  - Dieser Prozess kann 15-30 Minuten dauern"
echo "  - Der Container sollte vorher gesichert werden"
echo "  - Stelle sicher, dass genug Speicherplatz vorhanden ist"
echo ""

# Bestätigung einholen
read -p "Upgrade von Debian 11 -> 12 -> 13 jetzt starten? (ja/nein): " CONFIRM
if [ "$CONFIRM" != "ja" ]; then
    log_warn "Upgrade abgebrochen"
    exit 0
fi

echo ""
log_info "Starte Upgrade-Prozess..."
echo ""
sleep 2

# ===== UPGRADE AUF DEBIAN 12 =====
perform_upgrade "12" "bookworm"

# Version prüfen
CURRENT_VERSION=$(get_debian_version)
CURRENT_CODENAME=$(get_codename)
log_info "Aktuelle Version nach erstem Upgrade: Debian $CURRENT_VERSION ($CURRENT_CODENAME)"
echo ""

if [ "$CURRENT_VERSION" != "12" ]; then
    log_error "Upgrade auf Debian 12 fehlgeschlagen!"
    log_error "Aktuelle Version: $CURRENT_VERSION"
    exit 1
fi

log_info "Kurze Pause vor dem nächsten Upgrade..."
sleep 3
echo ""

# ===== UPGRADE AUF DEBIAN 13 =====
perform_upgrade "13" "trixie"

# Finale Version prüfen
FINAL_VERSION=$(get_debian_version)
FINAL_CODENAME=$(get_codename)

echo ""
echo "=========================================="
log_info "UPGRADE ERFOLGREICH ABGESCHLOSSEN!"
echo "=========================================="
log_info "Finale Version: Debian $FINAL_VERSION ($FINAL_CODENAME)"
echo ""

# Hinweise
log_warn "NÄCHSTE SCHRITTE:"
echo "  1. System-Logs auf Fehler prüfen: journalctl -xe"
echo "  2. Dienste überprüfen: systemctl --failed"
echo "  3. Bei Bedarf System neu starten"
echo ""

log_info "Alle sources.list Backups findest du in: /etc/apt/sources.list.backup-*"
echo ""

exit 0
