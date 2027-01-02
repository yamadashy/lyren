#!/bin/sh
# The pinned compiler of ../objects_checks.lyr: cc KIND OUTPUT [INPUT]. It counts its runs.
# A kind other than c writes the head of a file that no linker of these tests takes.
echo run >> "${0%/home/*}/runs"
head() { printf "$1" > "$2"; printf '%064d' 0 | tr 0 '\000' >> "$2"; }
[ "$(/usr/bin/uname)" = Darwin ] && oldest=-mmacosx-version-min=13.0
case $1 in
  c) exec /usr/bin/cc $oldest -O1 -c "$3" -o "$2" ;;
  cut) # the head of an object
    /usr/bin/cc $oldest -O1 -c "$3" -o whole
    dd if=whole of="$2" bs=200 count=1 2> /dev/null; rm whole ;;
  end) # an object without its last 8 bytes
    /usr/bin/cc $oldest -O1 -c "$3" -o whole
    dd if=whole of="$2" bs=1 count=$(($(wc -c < whole) - 8)) 2> /dev/null; rm whole ;;
  elf) head '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\001\000\267\000' "$2" ;;
  macho) head '\317\372\355\376\007\000\000\001\000\000\000\000\001\000\000\000' "$2" ;;
  archive) head '!<arch>\n' "$2" ;;
  text) echo 'not an object' > "$2" ;;
  none) ;;
  text_of) wc -c < "$3" > /dev/null && echo 'an object' > "$2" ;;
esac
