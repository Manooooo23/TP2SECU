# TP2 - Récupération de clefs AES en mémoire

Introduction à la Sécurité - L3 Informatique 2024-2025

## Rapport

[Télécharger le rapport (PDF)](rapport_tp2_aes.docx.pdf)

## Scripts

- `gdb_dump.sh` : Dump la mémoire d'openssl via gdb + gcore, puis lance aeskeyfind
- `run_aesrex.sh` : Lance openssl et exécute AES-REX pour extraire la clef des registres
- `debug_aesrex.sh` : Debug du dump GDB (affichage hex des registres xmm)
- `debug_aesrex2.sh` : Variante avec breakpoints sur fonctions AES-NI
- `extract_aeskey_registers.sh` : Extraction de la clef via breakpoint sur aesni_ecb_encrypt (lecture du key schedule via RCX)

## Prérequis

- `openssl`, `gdb`, `objdump`
- Compiler `aeskeyfind` et `rsakeyfind` (voir le rapport)
- Cloner `CryKeX` et `AES-REX`
