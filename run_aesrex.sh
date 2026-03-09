#!/bin/bash
# Script pour lancer openssl et AES-REX ensemble

WORKDIR="$(cd "$(dirname "$0")" && pwd)"
KEY=$(cat "$WORKDIR/clef-aes-128")
echo "=== Clef AES-128 à retrouver : $KEY ==="

# Nettoyage
rm -f /tmp/aes_pipe

# Créer un named pipe pour alimenter openssl lentement
mkfifo /tmp/aes_pipe

# Alimenter le pipe lentement en arrière-plan
(while true; do dd if=/dev/urandom bs=4096 count=1 2>/dev/null; sleep 1; done > /tmp/aes_pipe) &
FEEDER_PID=$!

# Lancer openssl en chiffrement continu
openssl enc -aes-128-ecb -K "$KEY" -nosalt -in /tmp/aes_pipe -out /dev/null &
OPENSSL_PID=$!

sleep 1

echo "OpenSSL PID: $OPENSSL_PID"
echo "Feeder PID: $FEEDER_PID"

# Vérifier que le processus tourne
if kill -0 $OPENSSL_PID 2>/dev/null; then
    echo "OpenSSL est actif"

    # Afficher les maps pour debug
    echo "=== Bibliothèques crypto chargées ==="
    cat /proc/$OPENSSL_PID/maps | grep 'crypt' | head -5

    # Lancer AES-REX
    echo "=== Lancement AES-REX ==="
    cd "$WORKDIR/AES-REX"
    bash aes-rex.sh -p $OPENSSL_PID
else
    echo "OpenSSL n'est plus actif!"
fi

# Nettoyage
kill $OPENSSL_PID 2>/dev/null
kill $FEEDER_PID 2>/dev/null
wait $OPENSSL_PID 2>/dev/null
wait $FEEDER_PID 2>/dev/null
rm -f /tmp/aes_pipe
