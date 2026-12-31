#!/bin/bash
# DeathCloud: uploads a prototype and prints a link to it that dies in 24 hours.
#
#   deathcloud.sh push [--wait] [--entry PAGE] FOLDER_OR_FILE
#   deathcloud.sh sign-out
#
# It ends with 1 when it stopped, and with 0 when nothing went wrong: the cloud is live, or the owner
# has yet to approve this machine. The lines say which. Waiting ends with 0 because an app may show
# any other number as a failure.
#
# An agent may show what a command prints only once it has ended. So a push that needs an approval
# prints the page's address and the code, and ends at once. The next one, with --wait, opens the page
# and waits. That way the owner has the code before the page.
#
# It talks to deathcloud.io only, changes nothing in the prototype, and never runs anything it is
# sent. It keeps one key, in ~/.config/deathcloud, which lets this machine upload.

set -uo pipefail
# The same rules for letters on every machine, and private modes for everything it writes.
export LC_ALL=C
umask 077
# Settings that would change what cd and tar do.
unset CDPATH TAR_OPTIONS

readonly version=5
readonly agent=claude-code
readonly max_files=2000
readonly max_megabytes=25
readonly max_bytes=$((max_megabytes * 1024 * 1024))

server=https://deathcloud.io
key_name=$agent
patience=100  # Seconds to wait for an approval in one run with --wait.
work=     # A folder for temporary files. It is deleted at the end.
running=  # The program that is being waited for.
sending=  # Set once the upload has started.
nothing='Nothing was uploaded.'

# ---- Printing and stopping

# Text without control characters, so that nothing it prints can steer a terminal.
clean() { printf '%s' "$1" | tr -d '\000-\037\177'; }

say() { printf '%s\n' "$(clean "$1")"; }

# Prints why it stopped, and that nothing was uploaded unless `nothing` is empty.
stop() {
  say "$1"
  if [ -n "$nothing" ]; then say "$nothing"; fi
  exit 1
}

clean_up() {
  if [ -n "$running" ]; then kill "$running" 2>/dev/null; fi
  if [ -n "$work" ]; then rm -rf "$work"; fi
}

interrupted() {
  if [ -n "$sending" ]; then
    say 'Stopped during the upload. If it went through, the cloud is on your account page: https://deathcloud.io/account'
  elif [ -n "$nothing" ]; then
    say 'Stopped. Nothing was uploaded.'
  fi
  exit 1
}

trap clean_up EXIT
trap interrupted INT TERM HUP

# Waits for a program in a way that a signal can end at once. What it prints goes to
# $work/printed.
run() {
  "$@" <&0 >"$work/printed" 2>/dev/null &
  running=$!
  wait "$running"
  local code=$?
  running=
  return "$code"
}

# A number of bytes in MB, rounded up to one decimal so that it never looks smaller than it is.
megabytes() {
  local tenths=$((($1 * 10 + 1048575) / 1048576))
  printf '%s.%s' $((tenths / 10)) $((tenths % 10))
}

# 1234 as 1,234.
grouped() {
  local number=$1 rest=
  while [ ${#number} -gt 3 ]; do
    rest=,${number:$((${#number} - 3))}$rest
    number=${number:0:$((${#number} - 3))}
  done
  printf '%s' "$number$rest"
}

# "1 file" or "3 files".
counted() {
  if [ "$1" -eq 1 ]; then printf '1 %s' "$2"; else printf '%s %s' "$(grouped "$1")" "$3"; fi
}

# A file's name when it is short and plain. The agent reads what is printed, and a strange name
# could hold a message for it.
plain_name() {
  local name=${1##*/}
  local pattern='^[A-Za-z0-9_.()+@-]+( [A-Za-z0-9_.()+@-]+){0,5}$'
  if [ ${#name} -le 60 ] && [[ $name =~ $pattern ]]; then printf '%s' "$name"; fi
}

# ---- Talking to the server

# Posts to the server and leaves the answer in $work/answer. curl reads the key or the request's
# secret from its input, so that it never shows in the list of running programs. curl's own
# settings file is ignored, and no redirect is followed.
post() {
  local path=$1 secret=$2
  shift 2
  : >"$work/answer"
  run curl -q --silent --config - --request POST --connect-timeout 15 \
    --proto "=${server%%:*}" --user-agent "deathcloud/$version" \
    --output "$work/answer" --write-out '%{size_upload}' "$@" "$server/api/agent/$path" \
    < <(if [ -n "$secret" ]; then printf 'header = "Authorization: Bearer %s"\n' "$secret"; fi)
}

# The first value with a name in an answer. An answer has one "name=value" a line.
value() {
  local line
  while IFS= read -r line; do
    if [ "${line%%=*}" = "$1" ]; then
      printf '%s' "${line#*=}"
      return
    fi
  done <"${2:-$work/answer}"
}

# Prints every line that the server wrote for a person.
say_answer() {
  local line
  while IFS= read -r line; do
    case $line in say=*) say "${line#say=}" ;; esac
  done <"${1:-$work/answer}"
}

unreachable() { stop 'DeathCloud could not be reached. Check your connection and try again.'; }

# ---- The key

is_secret() { [[ $1 =~ ^[A-Za-z0-9_-]{1,100}$ ]]; }

# Sets where the key is, or stops when it cannot be kept there.
find_key_folder() {
  local config=${XDG_CONFIG_HOME:-}
  case $config in /*) ;; *) config=$HOME/.config ;; esac
  key_folder=$config/deathcloud
  key_file=$key_folder/$key_name.key
  request_file=$key_folder/$key_name.request
}

prepare_key_folder() {
  if ! mkdir -p "$key_folder" 2>/dev/null || ! chmod 700 "$key_folder" 2>/dev/null ||
    ! : 2>/dev/null >"$key_folder/.writable"; then
    stop "This machine cannot keep its key: $key_folder cannot be written to."
  fi
  rm -f "$key_folder/.writable"
}

# The key this machine holds, or nothing.
read_key() {
  local found=
  if [ -f "$key_file" ]; then
    chmod 600 "$key_file" 2>/dev/null
    IFS= read -r found <"$key_file"
    if is_secret "$found"; then printf '%s' "$found"; fi
  fi
}

save_key() {
  if ! { printf '%s\n' "$1" >"$key_file.$$" && mv -f "$key_file.$$" "$key_file"; } 2>/dev/null; then
    rm -f "$key_file.$$"
    stop "This machine cannot keep its key: $key_folder cannot be written to."
  fi
}

# Opens the approval page, only when it is one, and only where there is a browser.
open_page() {
  local request=${1#"$server/approve?request="}
  if [ "$request" = "$1" ] || ! [[ $request =~ ^[0-9a-f-]+$ ]]; then return; fi
  if [ "$(uname)" = Darwin ]; then
    open "$1" >/dev/null 2>&1 </dev/null &
  elif [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
    xdg-open "$1" >/dev/null 2>&1 </dev/null &
  fi
}

# Asks for an approval, unless another session on this machine just did. Prints the address and the
# code of the request that counts, and ends. A new request is never waited for in the same run.
start_request() {
  post "requests?agent=$agent" '' --max-time 30
  case $(value status) in
    waiting) ;;
    '') unreachable ;;
    *)
      say_answer
      exit 1
      ;;
  esac
  is_secret "$(value secret)" || unreachable
  cp "$work/answer" "$request_file.$$"
  # A link is made only when no other session made one first.
  ln "$request_file.$$" "$request_file" 2>/dev/null
  rm -f "$request_file.$$"
  say_answer "$request_file" 2>/dev/null
  exit 0
}

forget_request() {
  if [ "$(value secret "$request_file" 2>/dev/null)" = "$1" ]; then rm -f "$request_file"; fi
}

# Leaves this machine's key in `key`, or ends. With `wait_for_owner` it opens the page and waits for
# a while. Without, it asks once and prints the lines of the request.
approve() {
  local secret status offset waited_until=$SECONDS
  if [ -n "$wait_for_owner" ]; then waited_until=$((SECONDS + patience)); fi
  offset=$(date +%z)
  if [ ! -f "$request_file" ]; then start_request; fi
  while true; do
    secret=$(value secret "$request_file" 2>/dev/null)
    status=
    if is_secret "$secret"; then
      post claim "$secret" --max-time 30 --header "UTC-Offset: $offset"
      status=$(value status)
    fi
    case $status in
      approved)
        key=$(value key)
        is_secret "$key" || unreachable
        save_key "$key"
        forget_request "$secret"
        return
        ;;
      denied | expired)
        # Another session on this machine may have taken the key a moment ago.
        run sleep 2
        forget_request "$secret"
        key=$(read_key)
        if [ -n "$key" ]; then return; fi
        # Nobody waited for a request from an earlier conversation, so a new one takes its place.
        if [ -z "$wait_for_owner" ] && [ "$status" = expired ]; then start_request; fi
        say_answer
        exit 1
        ;;
      waiting)
        if [ -z "$wait_for_owner" ]; then
          say_answer "$request_file" 2>/dev/null
          exit 0
        fi
        if [ -z "$(value opened "$request_file" 2>/dev/null)" ]; then
          printf 'opened=yes\n' >>"$request_file"
          open_page "$(value address "$request_file")"
        fi
        ;;
      *)
        key=$(read_key)
        if [ -n "$key" ]; then return; fi
        if ! is_secret "$secret"; then
          rm -f "$request_file"
          start_request
        fi
        ;;
    esac
    if [ $SECONDS -ge $waited_until ]; then
      if [ "$status" != waiting ]; then unreachable; fi
      say_answer
      exit 0
    fi
    run sleep 3
  done
}

# ---- The files

unreadable() { stop 'The files could not be read. Check that you can open all of them.'; }

# Stops when a folder is the whole disk, holds the home folder, or is one of its large folders.
refuse_whole_folders() {
  local name above=$HOME
  if [ "$folder" -ef / ]; then
    stop 'That is your whole disk. Name the folder with the prototype in it.'
  fi
  while [ -n "$above" ] && [ "$above" != / ]; do
    if [ "$folder" -ef "$above" ]; then
      stop 'That is your whole home folder. Name the folder with the prototype in it.'
    fi
    above=${above%/*}
  done
  for name in Desktop Documents Downloads; do
    if [ "$folder" -ef "$HOME/$name" ]; then
      stop "That is your whole $name folder. Name the folder with the prototype in it."
    fi
  done
}

# The project's name: the folder of its repository, or else the uploaded folder, or the one above
# it when the uploaded one is the usual place for built pages.
find_label() {
  local place=$folder above
  while [ -n "$place" ] && ! [ "$place" -ef "$HOME" ]; do
    if [ -e "$place/.git" ]; then
      printf '%s' "${place##*/}"
      return
    fi
    place=${place%/*}
  done
  above=${folder%/*}
  case ${folder##*/} in
    dist | build | out | _site | public)
      if [ -n "$above" ] && ! [ "$above" -ef "$HOME" ]; then
        printf '%s' "${above##*/}"
        return
      fi
      ;;
  esac
  printf '%s' "${folder##*/}"
}

# Files that hold keys, passwords or signed-in sessions. DeathCloud's server has the same list.
readonly secret_names='^\.env|\.env(\.(local|dev|development|prod|production|staging|test))?$|^(id_(rsa|dsa|ecdsa|ed25519)(_sk)?|credentials(\.(json|csv|ini|xml|ya?ml))?|secrets?\.(json|toml|ya?ml)|client_secret.*\.json|service[-_]?account.*\.json|.*firebase-adminsdk.*\.json|rootkey\.csv|.*accesskeys\.csv|htpasswd|kubeconfig)$|\.(pem|key|p8|p12|pfx|jks|keystore|kdbx|ppk|gpg|ovpn|keychain|keychain-db|tfvars|tfstate|har)$'

# Files that a build or a server turns into pages, or that set one up. No browser runs them. The
# server has these three lists too.
readonly source_endings='\.(tsx?|mts|cts|vue|svelte|astro|php|phtml|py|rb|erb|go|rs|java|kts?|cs|cshtml|razor|exs?|heex|swift|dart|scala|ejs|pug|njk|liquid|twig|j2|prisma|sql|sqlite3?)$'
readonly source_names='^((next|nuxt|vite|svelte|astro|remix|vue|webpack|rollup|parcel|gatsby|drizzle)[.-]config\.[cm]?[jt]s|tsconfig.*\.json|angular\.json|hugo\.(toml|ya?ml|json)|dockerfile|(docker-)?compose\.ya?ml|procfile|requirements\.txt|pyproject\.toml|gemfile|composer\.json|go\.mod|cargo\.toml|pom\.xml|build\.gradle)$'
readonly source_packages='"(next|nuxt|vite|astro|gatsby|parcel|webpack|react-scripts|@angular/core|@sveltejs/kit|@remix-run/[a-z-]+|@react-router/[a-z-]+|@nestjs/core|express|fastify|koa|hono|pg|mysql2?|mongodb|mongoose|sqlite3|better-sqlite3|prisma|@prisma/client|drizzle-orm|sequelize)"[[:space:]]*:'

# Stops when the listed files look like a project's source. `sign` is the first file that gave it
# away, or empty.
refuse_source() {
  if [ -z "$sign" ] && [ -n "$has_package" ]; then
    if [ -z "$has_top_page" ] || [ -n "$has_jsx" ] || grep -Eq "$source_packages" package.json; then
      sign=package.json
    fi
  fi
  if [ -z "$sign" ]; then return; fi
  sign=$(plain_name "$sign")
  stop "This looks like a project's source, because of ${sign:-a file in the folder}. Name the folder with the built pages instead."
}

# Whether the page that opens is among the listed files: the one that was named, or index.html, or
# the only page there is. A name can also be an address inside a single-page app. The server decides
# about letters outside ASCII, which have more than one spelling.
has_page() {
  local rest=$entry/ part path wanted=
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    rest=${rest#*/}
    case $part in
      '' | .) ;;
      ..) return 1 ;;
      *) wanted=$wanted${wanted:+/}$part ;;
    esac
  done
  if [ -z "$wanted" ]; then
    [ -n "$has_index" ] || [ "$pages" -eq 1 ]
    return
  fi
  if [[ $wanted == *[!\ -~]* ]]; then return 0; fi
  while IFS= read -r -d '' path; do
    case $path in
      "./$wanted") if [[ $wanted =~ \.[Hh][Tt][Mm][Ll]?$ ]]; then return 0; fi ;;
      "./$wanted/index.html" | "./$wanted.html") return 0 ;;
    esac
  done <"$work/files"
  [ -n "$has_index" ] && [ ${#wanted} -le 500 ] && [[ $wanted != *\\* ]] &&
    ! [[ $wanted =~ \.[A-Za-z0-9]+$ ]]
}

# Lists what a folder holds and leaves out what never belongs to a prototype: hidden files,
# installed packages, links and shell scripts. Leaves the files in $work/files, their number in
# `count`, and what was left out in `left_out`.
list_files() {
  local path name hidden=0 packages=0 links=0 scripts=0
  local sign='' segment='' has_package='' has_top_page='' has_jsx='' has_index='' has_video=''
  local pages=0
  count=0
  shopt -s nocasematch

  while IFS= read -r -d '' path; do
    # Nearly every folder has the first two, so they are left out without a word.
    case ${path##*/} in
      .git | .DS_Store) ;;
      node_modules) packages=1 ;;
      *) hidden=$((hidden + 1)) ;;
    esac
  done < <(find . -mindepth 1 \( -name '.*' -o -name node_modules \) -prune -print0 2>/dev/null)

  while IFS= read -r -d '' path; do
    links=$((links + 1))
  done < <(find . -mindepth 1 \( -name '.*' -o -name node_modules \) -prune -o -type l -print0 2>/dev/null)

  find . -mindepth 1 \( -name '.*' -o -name node_modules \) -prune -o -type f -print0 \
    >"$work/found" 2>/dev/null || unreadable
  # A settings file stops the upload although it is hidden, so that nobody believes it went along.
  find . -mindepth 1 \( -type d -name '.*' -o -name node_modules \) -prune -o \
    -type f -iname '.env*' -print0 >>"$work/found" 2>/dev/null || unreadable
  while IFS= read -r -d '' path; do
    name=${path##*/}
    if [[ $name =~ $secret_names ]]; then
      name=$(plain_name "$path")
      stop "${name:-A file in the folder} looks like a private key or a password file. Take it out of the folder and try again."
    fi
    case $name in
      *.d.ts) ;;
      # Also the ending of a piece of video, which has a list beside it.
      *.ts) segment=${segment:-$path} ;;
      *.m3u8) has_video=yes ;;
      *.jsx) has_jsx=yes ;;
      *) if [[ $name =~ $source_endings || $name =~ $source_names ]]; then sign=${sign:-$path}; fi ;;
    esac
    # These two compare letter by letter, as the server does.
    if [ "$path" = ./package.json ]; then has_package=yes; fi
    if [ "$path" = ./index.html ]; then has_index=yes; fi
    case $path in
      *.sh | *.bash | *.command | *.bat | *.cmd | *.ps1)
        scripts=$((scripts + 1))
        continue
        ;;
      *.html | *.htm)
        pages=$((pages + 1))
        if [ "$path" = "./$name" ]; then has_top_page=yes; fi
        ;;
    esac
    count=$((count + 1))
    printf '%s\0' "$path" >&3
  done 3>"$work/files" <"$work/found"

  shopt -u nocasematch

  if [ -z "$has_video" ]; then sign=${sign:-$segment}; fi
  refuse_source

  if ! has_page; then
    stop "There is no page to open in $shown_folder. DeathCloud needs a folder with an index.html, or one HTML file."
  fi
  if [ $count -gt $max_files ]; then
    stop "This has $(grouped $count) files. A cloud can have $(grouped $max_files) at most."
  fi

  local parts=()
  if [ $scripts -gt 0 ]; then parts+=("$(counted $scripts 'shell script' 'shell scripts')"); fi
  if [ $hidden -gt 0 ]; then parts+=("$(counted $hidden 'hidden file or folder' 'hidden files or folders')"); fi
  if [ $links -gt 0 ]; then parts+=("$(counted $links link links)"); fi
  if [ $packages -gt 0 ]; then parts+=(node_modules); fi
  left_out=
  local index last=$((${#parts[@]} - 1))
  for ((index = 0; index <= last; index++)); do
    if [ $index -eq 0 ]; then
      left_out=${parts[index]}
    elif [ $index -eq $last ]; then
      left_out="$left_out and ${parts[index]}"
    else
      left_out="$left_out, ${parts[index]}"
    fi
  done
}

# Adds up the files' sizes in `bytes`, and stops over the limit, naming the largest files.
measure_files() {
  local format path size largest='' number=0
  if stat -c %s . >/dev/null 2>&1; then format=(-c %s); else format=(-f %z); fi
  # In the same order as the list, so the two are read side by side.
  xargs -0 stat "${format[@]}" <"$work/files" >"$work/sizes" 2>/dev/null || unreadable
  bytes=0
  while IFS= read -r size <&4; do bytes=$((bytes + size)); done 4<"$work/sizes"
  if [ $bytes -le $max_bytes ]; then return; fi

  while IFS= read -r size <&4 && IFS= read -r -d '' path <&3; do
    path=$(plain_name "$path")
    if [ -n "$path" ]; then printf '%s %s\n' "$size" "$path"; fi
  done 3<"$work/files" 4<"$work/sizes" | sort -rn >"$work/largest"
  while [ $number -lt 3 ] && IFS=' ' read -r size path; do
    largest="$largest${largest:+, }$path"
    number=$((number + 1))
  done <"$work/largest"
  case $number in
    0) ;;
    1) largest=" The largest file is: $largest." ;;
    *) largest=" The largest files are: $largest." ;;
  esac
  stop "This is $(megabytes $bytes) MB. A cloud can be $max_megabytes MB at most.$largest"
}

# Packs the listed files into $work/archive, without the owner's user name or a Mac's notes about
# where a file came from.
pack_files() {
  local path from=. options
  # Two names for one file would be packed as a link, which the server leaves out.
  if [ -n "$(find . -type f -links +1 -print 2>/dev/null | head -n 1)" ]; then
    from=$work/copies
    while IFS= read -r -d '' path; do
      mkdir -p "$from/${path%/*}" && cp "$path" "$from/$path" || return 1
    done <"$work/files"
  fi
  case $(tar --version 2>/dev/null) in
    bsdtar*) options=(--no-xattrs --no-mac-metadata --uid 0 --gid 0 --uname '' --gname '') ;;
    *) options=(--owner=0 --group=0 --numeric-owner) ;;
  esac
  COPYFILE_DISABLE=1 run tar "${options[@]}" -czf "$work/archive" -C "$from" --null -T "$work/files"
}

# ---- The two commands

push() {
  local target folder shown_folder label left_out count bytes key code offset
  entry=
  wait_for_owner=
  target=
  while [ $# -gt 0 ]; do
    case $1 in
      --wait)
        wait_for_owner=yes
        shift
        ;;
      --entry)
        [ $# -ge 2 ] || usage
        entry=$2
        shift 2
        ;;
      -*) usage ;;
      *)
        [ -z "$target" ] || usage
        target=$1
        shift
        ;;
    esac
  done
  [ -n "$target" ] || usage

  if [ ! -d "$target" ] && [ ! -f "$target" ]; then
    local shown=$target
    [[ $shown =~ ^[A-Za-z0-9_.()+@~\ /-]{1,200}$ ]] || shown='that path'
    stop "There is nothing at $shown."
  fi
  if [ -d "$target" ]; then
    folder=$(cd -- "$target" 2>/dev/null && pwd -P)
    [ -n "$folder" ] || unreadable
    refuse_whole_folders
    label=$(find_label)
    cd -- "$folder" || exit 1
  else
    # One file goes alone, whatever else is in its folder.
    local name=${target##*/}
    case $target in */*) folder=${target%/*} ;; *) folder=. ;; esac
    folder=$(cd -- "${folder:-/}" && pwd -P)
    label=$(find_label)
    # Outside a repository, the folder around one file says nothing about it.
    if [ "$label" = "${folder##*/}" ] && [ ! -e "$folder/.git" ]; then label=${name%.*}; fi
    mkdir "$work/file"
    cp -- "$folder/$name" "$work/file/$name" 2>/dev/null || unreadable
    cd -- "$work/file" || exit 1
  fi
  label=$(clean "$label")
  shown_folder=$(plain_name "$label")
  shown_folder=${shown_folder:-this folder}

  list_files
  measure_files

  find_key_folder
  prepare_key_folder
  key=$(read_key)
  if [ -z "$key" ]; then approve; fi

  pack_files || unreadable
  if [ -n "$left_out" ]; then say "Left out: $left_out."; fi
  say "Uploading $shown_folder: $(counted "$count" file files), $(megabytes "$bytes") MB."

  # The clock that matters is tomorrow's, because the cloud dies then.
  offset=$(date -v+24H +%z 2>/dev/null || date -d '+24 hours' +%z 2>/dev/null || date +%z)
  sending=yes
  cd -- "$work" || exit 1
  post clouds "$key" --max-time 480 --form 'archive=@archive' --form-string "label=$label" \
    --form-string "entry=$entry" --form-string "utc-offset=$offset" --form-string "version=$version"
  code=$?
  sending=
  case $(value status) in
    live)
      say_answer
      exit 0
      ;;
    '')
      if [ $code -ne 0 ] && [ "$(cat "$work/printed")" = 0 ]; then unreachable; fi
      nothing=
      stop 'No answer came back. If the upload went through, the cloud is on your account page: https://deathcloud.io/account'
      ;;
    not-approved)
      if [ "$(read_key)" = "$key" ]; then rm -f "$key_file"; fi
      ;;
  esac
  say_answer
  exit 1
}

sign_out() {
  local key
  nothing=
  find_key_folder
  key=$(read_key)
  if [ -z "$key" ]; then
    say 'This machine is not signed in.'
    exit 0
  fi
  post sign-out "$key" --max-time 30
  if [ "$(value status)" != signed-out ]; then unreachable; fi
  rm -f "$key_file" "$request_file"
  say_answer
}

usage() {
  stop 'Use: deathcloud.sh push [--wait] [--entry PAGE] FOLDER_OR_FILE, or: deathcloud.sh sign-out.'
}

# Only tests set another server. It has to be on this machine, and it never sees the real key.
if [ -n "${DEATHCLOUD_URL:-}" ]; then
  if ! [[ $DEATHCLOUD_URL =~ ^http://(localhost|127\.0\.0\.1):[0-9]{1,5}$ ]]; then
    stop 'DEATHCLOUD_URL can only name this machine.'
  fi
  server=$DEATHCLOUD_URL
  key_name=$agent-test
  patience=${DEATHCLOUD_WAIT:-$patience}
fi

for program in curl tar; do
  command -v $program >/dev/null || stop "This machine needs $program."
done
work=$(mktemp -d "${TMPDIR:-/tmp}/deathcloud.XXXXXX") || stop 'There is no room for temporary files.'

command=${1:-}
[ $# -eq 0 ] || shift
case $command in
  push) push "$@" ;;
  sign-out)
    [ $# -eq 0 ] || usage
    sign_out
    ;;
  *) usage ;;
esac
