#!/bin/bash
# Script pour dumper la mémoire d'openssl via gdb
# On lance openssl dans gdb, on le laisse tourner, puis on fait un core dump

WORKDIR="$(cd "$(dirname "$0")" && pwd)"
KEY=$(cat "$WORKDIR/clef-aes-128")

echo "=== Clef AES-128 à retrouver : $KEY ==="

# Créer un fichier de commandes gdb
cat > /tmp/gdb_commands.txt << 'GDBEOF'
set pagination off
set confirm off
run &
shell sleep 1
interrupt
gcore /tmp/openssl_dump
kill
quit
GDBEOF

# Lancer openssl dans gdb avec un flux continu de données
# On utilise un FIFO pour contrôler l'entrée
mkfifo /tmp/openssl_fifo 2>/dev/null

# Lancer gdb avec openssl
echo "Lancement de gdb avec openssl..."
gdb -batch -x /tmp/gdb_commands.txt --args openssl enc -aes-128-ecb -K "$KEY" -nosalt -in /dev/urandom -out /dev/null 2>&1

echo ""
echo "=== Recherche de la clef AES dans le dump ==="
DUMPFILE=$(ls /tmp/openssl_dump.* 2>/dev/null | head -1)
if [ -n "$DUMPFILE" ]; then
    $WORKDIR/aeskeyfind/aeskeyfind "$DUMPFILE"
    echo ""
    echo "=== Clef originale pour comparaison : $KEY ==="
    rm "$DUMPFILE"
else
    echo "Pas de dump trouvé, essai avec approche alternative..."
fi

rm /tmp/openssl_fifo 2>/dev/null
rm /tmp/gdb_commands.txt 2>/dev/null
