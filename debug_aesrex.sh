#!/bin/bash
# Script pour debugger AES-REX et comprendre le dump GDB

WORKDIR="$(cd "$(dirname "$0")" && pwd)"
KEY=$(cat "$WORKDIR/clef-aes-128")
echo "=== Clef AES-128 : $KEY ==="

# Nettoyage
rm -f /tmp/aes_pipe

# Créer un named pipe
mkfifo /tmp/aes_pipe

# Alimenter lentement
(while true; do dd if=/dev/urandom bs=4096 count=1 2>/dev/null; sleep 1; done > /tmp/aes_pipe) &
FEEDER_PID=$!

# Lancer openssl
openssl enc -aes-128-ecb -K "$KEY" -nosalt -in /tmp/aes_pipe -out /dev/null &
OPENSSL_PID=$!
sleep 1

echo "OpenSSL PID: $OPENSSL_PID"

if ! kill -0 $OPENSSL_PID 2>/dev/null; then
    echo "ERREUR: OpenSSL n'est plus actif"
    kill $FEEDER_PID 2>/dev/null
    rm -f /tmp/aes_pipe
    exit 1
fi

# Trouver la libcrypto
libcrypto=$(cat /proc/$OPENSSL_PID/maps | grep 'lib.*.crypt' | head -n 1)
address=$(echo "$libcrypto" | cut -d '-' -f 1)
location=$(echo '/')$(echo "$libcrypto" | cut -d '/' -f 2-)
echo "Address base: 0x$address"
echo "Library: $location"

# Trouver les breakpoints AES-NI
breaks=$(objdump -d "$location" | grep -B10 'aesenc %xmm1,%xmm2' | grep 'xorps  %xmm0' | cut -d ':' -f 1 | tr -d ' ')
if [ -z "$breaks" ]; then
    breaks=$(objdump -d "$location" | grep -B5 'aesenc %xmm1,%xmm0' | grep 'pxor   %xmm1,%xmm0' | cut -d ':' -f 1 | tr -d ' ')
    echo "Using libgcrypt pattern"
fi
echo "Breakpoints offsets: $breaks"

# Construire la commande gdb
debug="-p $OPENSSL_PID -nh -q -batch "
for brk in $breaks; do
    debug="$debug -ex 'tbreak *0x${address}+0x${brk}'"
done

# Modifier l'affichage pour utiliser le format hex au lieu de uint128
debug="$debug -ex 'continue'"
debug="$debug -ex 'print/x \$xmm0.v2_int64'"
debug="$debug -ex 'print/x \$xmm1.v2_int64'"
debug="$debug -ex 'print /x \$rax'"
debug="$debug -ex 'print /x \$rdx'"
debug="$debug -ex 'print /x \$r9'"
debug="$debug -ex 'print /x \$r15'"

echo ""
echo "=== Commande GDB ==="
echo "gdb $debug"
echo ""

# Exécuter gdb
echo "=== Exécution GDB ==="
raw_dump=$(echo "$debug" | xargs gdb 2>/dev/null)
echo "$raw_dump"
echo ""
echo "=== DUMP filtré ==="
echo "$raw_dump" | grep -E '\$[1-6]'

# Essayons aussi avec v16_int8 pour voir les octets individuels
echo ""
echo "=== Seconde tentative avec v16_int8 ==="
debug2="-p $OPENSSL_PID -nh -q -batch "
for brk in $breaks; do
    debug2="$debug2 -ex 'tbreak *0x${address}+0x${brk}'"
done
debug2="$debug2 -ex 'continue'"
debug2="$debug2 -ex 'print/x \$xmm0.v16_int8'"
debug2="$debug2 -ex 'print/x \$xmm1.v16_int8'"

raw_dump2=$(echo "$debug2" | xargs gdb 2>/dev/null)
echo "$raw_dump2" | grep -E '\$[1-2]'

# Nettoyage
kill $OPENSSL_PID $FEEDER_PID 2>/dev/null
wait $OPENSSL_PID 2>/dev/null
wait $FEEDER_PID 2>/dev/null
rm -f /tmp/aes_pipe

echo ""
echo "=== Clef attendue : $KEY ==="
