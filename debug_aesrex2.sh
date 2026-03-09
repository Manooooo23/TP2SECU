#!/bin/bash
# Approach: use gdb to launch openssl directly, set breakpoints on AES-NI, then run

WORKDIR="$(cd "$(dirname "$0")" && pwd)"
KEY=$(cat "$WORKDIR/clef-aes-128")
echo "=== Clef AES-128 : $KEY ==="

# Créer un gros fichier aléatoire (500MB pour que ça prenne du temps)
dd if=/dev/urandom of=/tmp/bigfile_aes.bin bs=1M count=500 2>/dev/null &
DD_PID=$!
echo "Création du fichier de test (500MB)..."
wait $DD_PID
echo "Fichier créé"

# Trouver la libcrypto utilisée par openssl
OPENSSL_PATH=$(which openssl)
echo "OpenSSL: $OPENSSL_PATH"

# Trouver la libcrypto
LIBCRYPTO=$(ldd $OPENSSL_PATH | grep libcrypto | awk '{print $3}')
echo "Libcrypto: $LIBCRYPTO"

# Trouver les offsets des instructions AES-NI
breaks=$(objdump -d "$LIBCRYPTO" | grep -B10 'aesenc %xmm1,%xmm2' | grep 'xorps  %xmm0' | cut -d ':' -f 1 | tr -d ' ')
if [ -z "$breaks" ]; then
    breaks=$(objdump -d "$LIBCRYPTO" | grep -B5 'aesenc %xmm1,%xmm0' | grep 'pxor   %xmm1,%xmm0' | cut -d ':' -f 1 | tr -d ' ')
fi
echo "Nombre de breakpoints: $(echo "$breaks" | wc -w)"

# Construire les commandes de breakpoint pour gdb
# On utilise des breakpoints sur la bibliothèque dynamique
# Avec gdb, on peut mettre des breakpoints sur des adresses relatives
GDB_CMDS="/tmp/gdb_aesrex.gdb"
cat > $GDB_CMDS << 'EOF'
set pagination off
set confirm off
set breakpoint pending on
EOF

# Prendre seulement le premier breakpoint pour simplifier
FIRST_BREAK=$(echo "$breaks" | head -1)
echo "Premier breakpoint offset: $FIRST_BREAK"

cat >> $GDB_CMDS << EOF
# Le breakpoint sera résolu après le chargement de la lib
tbreak *(_GLOBAL_OFFSET_TABLE_+0x$FIRST_BREAK)
run
print/x \$xmm0.v16_int8
print/x \$xmm1.v16_int8
print /x \$rax
print /x \$rdx
print /x \$r9
print /x \$r15
quit
EOF

echo ""
echo "=== Tentative alternative: breakpoints directs via gdb ==="

# Approach alternative : on sait que l'adresse de la lib sera déterminée au runtime
# On utilise 'break' avec le nom de la fonction si possible
# Cherchons les fonctions AES dans libcrypto
echo "Fonctions AES dans libcrypto:"
nm -D "$LIBCRYPTO" 2>/dev/null | grep -i aes | grep -i encrypt | head -10

# Utilisons un breakpoint sur une fonction connue
cat > $GDB_CMDS << EOF
set pagination off
set confirm off
set breakpoint pending on
break aesni_ecb_encrypt
commands
silent
print/x \$xmm0.v16_int8
print/x \$xmm1.v16_int8
print /x \$rax
print /x \$rdx
print /x \$r9
print /x \$r15
continue
end
run
quit
EOF

echo ""
echo "=== Exécution de gdb ==="
timeout 30 gdb -batch -x $GDB_CMDS --args openssl enc -aes-128-ecb -K "$KEY" -nosalt -in /tmp/bigfile_aes.bin -out /dev/null 2>&1 | head -50

# Nettoyage
rm -f /tmp/bigfile_aes.bin $GDB_CMDS

echo ""
echo "=== Clef attendue : $KEY ==="
