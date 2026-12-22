# The keyboard layouts Kaizian offers, and the XKB layout for the console keymaps systemd's
# kbd-model-map lacks. Setup > Keyboard reads both (default/input-methods/typing_setup.py), so
# the desktop types what the console does. Sourced; defines data and one function.

# The English layouts lead, then everything else alphabetically, so the default and its
# variants come first in a picker however long the list grows.
# shellcheck disable=SC2034 # read by typing_setup.py
KAIZIAN_KEYBOARD_LAYOUTS=$'English (US)|us
English (UK)|uk
English (US, Dvorak)|dvorak
English (US, Colemak)|colemak
Belarusian|by
Belgian|be-latin1
Bulgarian|bg-cp1251
Chinese (Simplified, Pinyin)|us|pinyin
Croatian|croat
Czech|cz
Danish|dk-latin1
Dutch|nl
Estonian|et
Finnish|fi
French|fr-latin1
French (Canada)|cf
French (Switzerland)|fr_CH-latin1
Georgian|ge
German|de-latin1
German (Switzerland)|de_CH-latin1
Greek|gr
Hebrew|il
Hong Kong (Cangjie)|us|cangjie5
Hungarian|hu
Icelandic|is-latin1
Irish|ie
Italian|it
Japanese|jp106|mozc
Japanese (US keyboard)|us|mozc
Kazakh|kazakh
Korean|us|hangul|kr:kr104
Kyrgyz|kyrgyz
Lao|us||la
Latvian|lv
Lithuanian|lt
Macedonian|mk-utf
Norwegian|no-latin1
Polish|pl
Portuguese|pt-latin1
Portuguese (Brazil)|br-abnt2
Romanian|ro
Russian|ru
Serbian|sr-latin
Slovak|sk-qwertz
Slovenian|slovene
Spanish|es
Spanish (Latin American)|la-latin1
Swedish|sv-latin1
Taiwan (Zhuyin)|us|chewing
Tajik|tj_alt-UTF8
Turkish|trq
Ukrainian|ua'

# The XKB layout for each keymap in the list above that systemd's kbd-model-map
# lacks. The values come from the kbd-model-map rows of the nearest keymaps.
# kbd's cz is QWERTY, and bg-cp1251 is phonetic. A non-Latin layout keeps US as
# its second layout, so the shared password stays typeable. Prints "layout
# variant options" with "-" for an empty field, or returns 1 for other keymaps.
kaizian_keymap_xkb_extra() {
  local layout variant=- options=- switch=grp:shifts_toggle,grp_led:scroll
  case $1 in
    colemak) layout=us variant=colemak ;;
    bg-cp1251) layout=bg,us variant=phonetic, options=$switch ;;
    cz) layout=cz,us variant=qwerty, options=$switch ;;
    de_CH-latin1) layout=ch ;;
    kyrgyz) layout=kg,us options=$switch ;;
    no-latin1) layout=no ;;
    pl) layout=pl ;;
    ua) layout=ua,us options=$switch ;;
    *) return 1 ;;
  esac
  printf '%s %s %s\n' "$layout" "$variant" "$options"
}
