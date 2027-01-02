# Build programs of a package that brings C code, see ../objects_checks.lyr. $L is lyr,
# and checks.txt has what this prints on each host.
umask 022
case $(uname) in
  Darwin) here=aarch64-macos there=x86_64-linux-none ;;
  *) here=x86_64-linux-none there=aarch64-macos ;;
esac
mkdir -p home/tools/cc/1.0/bin kit app
cp cc.sh home/tools/cc/1.0/bin/cc
chmod 755 home/tools/cc/1.0/bin/cc
cp root.txt .config.lyr
export LYREN_HOME="$PWD/home"
place=$(pwd -P)
said() { echo "== $1"; }
runs() { wc -l < runs | tr -d ' '; : > runs; }
lyr() {
  $L "$@" > out.txt 2>&1 < /dev/null; status=$?
  sed "s,$place/,,g; s/$here/HERE/g; s/$there/THERE/g; s/  [0-9]* bytes//" out.txt
  [ $status = 0 ] || echo "exit $status"
  return $status
}
tests() {
  wanted=$1 text=$2; shift 2
  lyr test "$@" > said.txt; [ $? = $wanted ] && grep -c "$text" said.txt
}
built() { lyr build "//app:$1" && ".work/dev/app/$1"; }
kit() { sed "s/HERE/$here/; s/OTHER/$there/; $1" kit.txt > kit/.config.lyr; }
app() { sed "s/FIRST/$1/" app.txt > app/.config.lyr; }
adds() { echo "unsigned kit_add(unsigned a, unsigned b) { return $1; }"; }
kit; app add
cp add.txt kit/add.lyr
sed 's/kit_add/kit_same/; s/double/triple/; s/2$/3/' add.txt > kit/other.lyr
echo 'let {pub} one := 1' > kit/twin.lyr
cp app_main.txt app/app.lyr
cp plain.txt app/plain.lyr
cp suite.txt app/checks.lyr
cp user.txt kit/user.lyr
adds 'a + b' > kit/add.c
same='unsigned kit_same(unsigned a, unsigned b) { return a + b; }'
echo "$same" > kit/same.c
: > runs

said "a program that calls no C of the library links none and runs no generator"
built plain; runs
# The same program without the field has the same key.
kit '/^  objects := \[$/,/^  \],$/d; /^  objects := /d; s/, objects := .*/)/'
built plain; kit

said "a program that calls it links each file once, and the next build is the same"
built app; runs
built app; runs

said "the copy of an object is not written through a symlink"
copy=$(find .work -name '*.1')
rm "$copy" "${copy%.1}" "${copy%.1}.key"
echo kept > victim; ln -s "$PWD/victim" "$copy"
built app; cat victim
rm "$copy"; built app > /dev/null; : > runs

said "other C code makes another program, and the old code the old one"
adds 'a * b' > kit/add.c
built app; runs
built plain
adds 'a + b' > kit/add.c
built app; runs

said "a suite links them as well, also with its coverage, but not as a file"
# On Linux no suite calls C yet, with or without objects, since it has its arguments too.
case $(uname) in
  Darwin) ends=0 one='ok adds in C' two=$one alone=1 three='takes a file links none' ;;
  *) ends=2 one='import of a service beside C' two='Not evaluated yet' alone=2 three=$one ;;
esac
tests $ends "$one" //app:checks
tests $ends "$two" --coverage //app:checks
tests $alone "$three" app/checks.lyr

said "only a build for its own machine runs the generator of an object"
lyr build; runs
lyr build //kit:there
lyr plan | grep '^object' | sort

said "another generator can read the object, and then a build of everything makes it"
rm kit/here.o
kit 's/targets := \[here, /targets := [here, about, /'; lyr build; runs

said "a command that takes a file links no objects"
lyr exec app/app.lyr
lyr build app/app.lyr --out app/out
lyr exec app/plain.lyr

said "a file with a function of the system needs nothing from above its workspace"
# Nobody can read the configuration there. On Linux a program that root runs can.
mkdir -p above/inner
echo 'let' > above/.config.lyr; chmod 000 above/.config.lyr
echo 'let env.std.build.(full, workspace)' > above/inner/.config.lyr
echo 'let {pub} root := workspace (dialect := full)' >> above/inner/.config.lyr
sed 's/"kit_add"/"abs"/; s/u32 -> u32 -> u32 := m/u32 -> u32 := m/' add.txt > above/inner/part.lyr
sed 's/deps.kit.add.(kit_add)/part.(kit_add)/; s/kit_add 2 3/kit_add 5/' app_main.txt \
  > above/inner/main.lyr
lyr exec above/inner/main.lyr
rm -rf above

said "a program for another machine is an object that nobody has linked yet"
# Only a Mac checks this, and says nothing if it is so. Its type in the header is 1. Linux
# cannot make a program that calls C for another machine yet.
if [ "$(uname)" = Darwin ]; then
  lyr build --target x64_linux app/app.lyr --out app/there > /dev/null
  [ "$(od -An -tx1 -j16 -N2 app/there | tr -d ' ')" = 0100 ] || echo "not an object"
fi

said "no entry for the target"
kit "/^    (target := \"$here\"/d"
built app; built plain

said "a function of a framework or a library of macOS needs no object"
# Only a Mac has these. It says nothing if the program runs as a target and as a file.
provided() {
  cat > kit/add.lyr << END
let env.core.num.($2)

let {pub} asked : () -> $2 := foreign (
  symbol := "$1", target := "aarch64-macos", convention := "aapcs64",
  failure := "infallible", $3,
)
END
  built app | grep -qx true || cat out.txt
  lyr exec app/app.lyr | grep -qx true || cat out.txt
}
if [ "$(uname)" = Darwin ]; then
  cat > app/app.lyr << 'END'
let env.deps.kit.add.(asked)
let env.std.io.(println)

let main := | () -> println "${1 < asked ()}"
END
  provided zlibCompileFlags u64 'library := "z"'
  sed -i '' 's/1 </1.0 </' app/app.lyr
  provided CFAbsoluteTimeGetCurrent f64 'framework := "CoreFoundation"'
  # An object that has the function as well would take its place, so this has to fail.
  kit; sed '/^let env/d; /double/d' add.txt >> kit/add.lyr
  sed -i '' 's/(f64)/(f64, u32)/' kit/add.lyr
  sed -i '' 's/(asked)/(asked, kit_add)/; s/1.0 < asked ()/kit_add 2 3} ${&/' app/app.lyr
  built app | grep -qx '5 true' || cat out.txt
  twice='//kit:twin both define the C symbol CFAbsoluteTimeGetCurrent.'
  name='CFAbsoluteTimeGetCurrent(void) { return 0; }'
  for other in "double $name" "__attribute__((weak)) double $name" \
    '__attribute__((common)) int CFAbsoluteTimeGetCurrent;'; do
    echo "$(adds 'a + b') $other" > kit/add.c
    built app | grep -qx "lyr: macOS and $twice" || cat out.txt
  done
  adds 'a + b' > kit/add.c
  cp add.txt kit/add.lyr
  cp app_main.txt app/app.lyr
  built app > /dev/null
fi

said "another library with the source brings no object either"
kit "/^    (target := \"$here\"/d; s/twin, add, other\])/twin, alias, add, other])/"
built app; lyr exec app/app.lyr
kit 's/twin, add, other\])/twin, add, other, alias])/'
lyr exec app/app.lyr

said "a file that only an import finds belongs to the library that imports it"
cp add.txt kit/calls.lyr
echo 'let {pub} env.package.calls.(double, kit_add)' > kit/add.lyr
kit; built app
kit "/^    (target := \"$here\"/d"; built app
kit; lyr exec app/app.lyr
kit 's/other\])/other, user])/'; lyr build //kit:user
# Twin leads to a module below that one and not to it, so its object does not count.
mkdir kit/calls
echo 'let {pub} one := 1' > kit/calls/child.lyr
echo 'let {pub} env.package.calls.child.(one)' > kit/twin.lyr
echo 'let {pub} env.package.twin.(one)' >> kit/add.lyr
kit "/^    (target := \"$here\"/d"; built app
rm -r kit/calls
# Sources are read once, as the driver has little memory.
{
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
    sed "s/kit_add/kit_$i/g; /double/d" add.txt > kit/calls$i.lyr
    echo "let {pub} env.package.calls$i.(kit_$i)"
  done
  awk 'BEGIN { for (i = 0; i < 9000; i++) print "// A comment makes this source a long one, which takes much room." }'
} > kit/add.lyr
{
  echo 'let env.std.io.(println)'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
    echo "let env.deps.kit.add.(kit_$i)"
    adds 'a + b' | sed "s/kit_add/kit_$i/" >> many.c
    echo "    let _ := kit_$i 1 2;" >> many.txt
  done
  echo 'let main :='; echo '  | () -> ('; cat many.txt; echo '    println "${kit_1 1 2}"'; echo '  )'
} > app/app.lyr
cp kit/add.c add.c; cp many.c kit/add.c
kit; built app
cp add.c kit/add.c; rm kit/calls[0-9]*.lyr
echo 'let {pub} one := 1' > kit/twin.lyr
cp app_main.txt app/app.lyr
cp add.txt kit/add.lyr

said "so does one in a unit so long that it is compiled in parts"
lines() { awk 'BEGIN { for (i = 0; i < 300000; i++) print "" }'; }
# A file in front of the declaration has the name as well, and its text in a comment.
{ echo 'let env.package.twin.(one)'; sed '/^let {pub} double/d' add.txt; lines; } > kit/add.lyr
{ echo '// This is not where "kit_add" is from.'; echo 'let {pub} one := 1 // symbol := "kit_add"'; } \
  > kit/twin.lyr
{ cat app_main.txt; lines; } > app/app.lyr
built app
kit "/^    (target := \"$here\"/d"; built app
kit; lyr exec app/app.lyr
cp add.txt kit/add.lyr
cp app_main.txt app/app.lyr

said "a program of the package has to name the library as well"
kit 's/other\])/other, user])/'
lyr build //kit:user

said "two libraries define one symbol, also one that no C code can have"
kit; app 'add, other'
echo "$same $(adds 9)" > kit/same.c
built app
raw='unsigned raw(void) __asm__("raw"); unsigned raw(void) { return 1; }'
echo "$same $raw" > kit/same.c
echo "$(adds 'a + b') $raw" > kit/add.c
built app
# A symbol can stand for another one, on a Mac also for one of another file.
case $(uname) in Darwin) means=_far ;; *) means=kit_add ;; esac
raw="__asm__(\".globl raw\"); __asm__(\"raw = $means\");"
echo "$(adds 'a + b') $raw" > kit/add.c
built app

said "a weak or a common symbol is no second one"
both='__attribute__((common)) int kit_both;'
echo "$(adds 'a + b') $both" > kit/add.c
echo "$same $both __attribute__((weak)) $(adds 9)" > kit/same.c
built app

said "a library stands before those that it depends on, and the order is in the key"
echo "__attribute__((weak)) $(adds 'a + b')" > kit/add.c
built app
kit 's/^  deps    := \[twin\],$//'; built app
app 'other, add'; built app
app 'add, other'; built app
app add; adds 'a + b' > kit/add.c

said "no generator makes the file, which is there or not"
kit 's/targets := \[here, /targets := [/'
built app; built plain
rm kit/here.o
built app
# A workspace without a program and without a generator does not build it either.
cp app/.config.lyr app_config
sed -i.old 's/targets := .*/targets := [])/' app/.config.lyr
kit 's/targets := .*/targets := [add])/; s/deps    := \[twin\],//'; lyr build
cp app_config app/.config.lyr

said "the planner refuses these for every program"
kit 's,file := "here.o",file := "../here.o",'; built plain
kit 's,file := "here.o",file := "/tmp/here.o",'; built plain
kit "s/$there/$here/"; built plain
kit "s/$there/x86_64-linux/"; built plain

said "the header says what a file is"
for kind in elf macho archive text none; do
  kit "s/\\[\"c\", \"here.o\", \"add.c\"\\]/[\"$kind\", \"here.o\"]/"; built app
done
kit; built app

said "the linker and no one before it refuses an object that ends too early"
# The driver reads the symbols for two files, which define one symbol here.
app 'add, other'; adds 'a * b' | sed 's/^/unsigned kit_same(unsigned a) { return a; } /' > kit/add.c
for kind in cut end; do
  kit "s/\\[\"c\", \"here.o\"/[\"$kind\", \"here.o\"/"
  built app | sed -n '/^lyr: \/\//p; /^exit/p'
done
app add; adds 'a + b' > kit/add.c
