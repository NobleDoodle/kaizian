# A language the install media preset (/etc/kaizian/language) becomes this
# user's desktop language; the system step generated its locale.
code=
[[ -r /etc/kaizian/language ]] && read -r code </etc/kaizian/language
if [[ -n $code ]]; then
  "$KAIZIAN_PATH/bin/kaizian-language" seed "$code" || echo "Could not set the preset language $code" >&2
fi
