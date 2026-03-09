#!/bin/bash
# Script pour extraire la clef AES des registres CPU via GDB
# On lance openssl depuis gdb et on met un breakpoint sur xorps (round key XOR)

WORKDIR="$(cd "$(dirname "$0")" && pwd)"
KEY=$(cat "$WORKDIR/clef-aes-128")
echo "=== Clef AES-128 à retrouver : $KEY ==="

# Créer un fichier de test
dd if=/dev/urandom of=/tmp/bigfile_aes.bin bs=1M count=100 2>/dev/null
echo "Fichier de test créé (100MB)"

LIBCRYPTO=/usr/lib/x86_64-linux-gnu/libcrypto.so.3

# Trouver l'offset de la première instruction xorps avant aesenc
# C'est le moment où xmm0 contient la round key et xmm2 le plaintext
XORPS_OFFSET=$(objdump -d "$LIBCRYPTO" | grep -B10 'aesenc %xmm1,%xmm2' | grep 'xorps  %xmm0' | head -1 | cut -d ':' -f 1 | tr -d ' ')
echo "Offset xorps: 0x$XORPS_OFFSET"

# Créer le script gdb
# On utilise un breakpoint relatif à la base de libcrypto (résolu au runtime)
cat > /tmp/gdb_extract_key.gdb << GDBEOF
set pagination off
set confirm off

# Mettre un breakpoint au chargement de la bibliothèque pour connaître son adresse
set breakpoint pending on

# On va utiliser un breakpoint sur l'adresse calculée
# D'abord, on s'arrête au début pour que les bibliothèques soient chargées
break main
run
delete breakpoints

# Maintenant, chercher l'adresse de base de libcrypto
shell cat /proc/\$(pgrep -n openssl)/maps | grep 'r-xp.*libcrypto' | head -1 | cut -d'-' -f1 > /tmp/libcrypto_base.txt

# Lire la base
set \$base = 0x$(cat /dev/null)
# On ne peut pas lire un fichier dans gdb facilement, utilisons une approche différente
# Mettons un breakpoint sur la fonction directement
break aesni_ecb_encrypt
commands
silent
# À l'entrée de la fonction, avancer jusqu'au xorps
# La clef AES est dans la structure pointée par le 3ème argument (clef schedule)
# xmm0 sera rempli avec la round key pendant l'exécution
# Plutôt, examinons la mémoire du key schedule directement
# Le 3ème argument (rdx sur x86_64) pointe vers le key schedule
# Pour AES-128, la clef originale est les 16 premiers octets du key schedule
set \$ks = (unsigned char *)\$rdx
printf "KEY SCHEDULE (first 16 bytes = original key):\n"
printf "%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x\n", \$ks[0], \$ks[1], \$ks[2], \$ks[3], \$ks[4], \$ks[5], \$ks[6], \$ks[7], \$ks[8], \$ks[9], \$ks[10], \$ks[11], \$ks[12], \$ks[13], \$ks[14], \$ks[15]
continue
end
continue
quit
GDBEOF

echo ""
echo "=== Exécution GDB ==="
timeout 30 gdb -batch -x /tmp/gdb_extract_key.gdb --args openssl enc -aes-128-ecb -K "$KEY" -nosalt -in /tmp/bigfile_aes.bin -out /dev/null 2>&1 | grep -E '(KEY SCHEDULE|^[0-9a-f]{32})'

# Nettoyage
rm -f /tmp/bigfile_aes.bin /tmp/gdb_extract_key.gdb /tmp/libcrypto_base.txt

echo ""
echo "=== Clef attendue : $KEY ==="
