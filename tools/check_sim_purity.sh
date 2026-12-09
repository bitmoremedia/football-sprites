#!/usr/bin/env bash
# tools/check_sim_purity.sh
# Guard for the pure, deterministic simulation and for the match library
# boundary. Two passes over every .lua file, each reporting file:line.
#
# STRICT pass (match/sim, or the directory given as the first argument):
#   Bytecode (exact, cannot be fooled by aliases, _G, odd spacing or a
#   statement split over lines; the files are compiled, never run):
#     * no global may be written (a missing `local` is hidden state that no
#       snapshot holds)
#     * the only globals that may be read are
#         math require type ipairs select error assert string table
#       plus pairs and next on a line that ends with the comment
#         -- purity:sorted
#       so os, io, go, msg, vmath, tostring, setmetatable, print, _G, rawget,
#       loadstring and every other name are refused wherever they appear
#     * no `..` (it turns numbers into strings) and no `^`
#   Source text (comments and string contents ignored):
#     * math.<name> only from: sqrt floor ceil abs min max huge frexp ldexp
#     * string.<name> only: byte.  table.<name> only: sort insert remove concat
#     * math, string and table may not be used bare (aliasing them would hide
#       the member checks)
#     * no :format( on anything, no arithmetic on a string literal
#     * require only as a direct call with a literal "match.sim.<module>"
#
# BOUNDARY pass (only when no directory is given: match/api.lua and
# match/config/*.lua; or the directory given after --boundary):
#     * no global written; globals read only from the plain Lua base library
#       (no engine namespace, no os / io / debug / package / print)
#     * require only as a direct call with a literal "match.sim.*" or
#       "match.config.*" string
#
# Usage: tools/check_sim_purity.sh [directory]
#        tools/check_sim_purity.sh --boundary directory
# Exit status: 0 clean, 1 violations found, 2 usage or setup problem.

set -u

# (In this repo the match library is under playground/: its match/ is ROOT's.)
ROOT="$(cd "$(dirname "$0")/../playground" && pwd)"

if ! command -v luajit >/dev/null 2>&1; then
	echo "check_sim_purity: luajit not found (needed for the bytecode pass)" >&2
	exit 2
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/check_sim_purity.XXXXXX")" || exit 2
trap 'rm -rf "$TMP"' EXIT

# list_lua DIR... -> the sorted .lua files under them, one per line
list_lua() {
	find "$@" -type f -name '*.lua' | LC_ALL=C sort
}

# run_pass MODE FILE... : prints the violations, returns 0 when there are none
run_pass() {
	local mode="$1"
	shift
	local out="$TMP/$mode.txt"
	: >"$out"

	LC_ALL=C awk -v SQ="'" -v MODE="$mode" '
function report(msg) {
	printf "%s:%d: %s\n    %s\n", FILENAME, FNR, msg, trimmed
}

# Strip comments and blank out string contents, carrying block comments and
# long strings across lines. Sets the globals code (cleaned line) and
# literal_requires (count of require "literal" seen on this line).
function scan(line,    i, n, c, j, d, s, rest, idx) {
	code = ""
	literal_requires = 0
	i = 1
	n = length(line)
	while (i <= n) {
		if (mode != 0) {
			idx = index(substr(line, i), closer)
			if (idx == 0) { i = n + 1; continue }
			i = i + idx + length(closer) - 1
			if (mode == 2) code = code "\"\""
			mode = 0
			continue
		}
		c = substr(line, i, 1)
		if (c == "-" && substr(line, i, 2) == "--") {
			rest = substr(line, i + 2)
			if (match(rest, /^\[=*\[/)) {
				closer = substr(rest, 1, RLENGTH)
				gsub(/\[/, "]", closer)
				mode = 1
				i = i + 2 + RLENGTH
				continue
			}
			i = n + 1
			continue
		}
		if (c == "\"" || c == SQ) {
			j = i + 1
			s = ""
			while (j <= n) {
				d = substr(line, j, 1)
				if (d == "\\") { s = s substr(line, j, 2); j += 2; continue }
				if (d == c) break
				s = s d
				j++
			}
			if (code ~ /(^|[^A-Za-z0-9_.:])require[ \t]*\(?[ \t]*$/) {
				literal_requires++
				if (s !~ allowed_require)
					report("require of \"" s "\": " require_rule)
			}
			code = code "\"\""
			i = j + 1
			continue
		}
		if (c == "[" && match(substr(line, i), /^\[=*\[/)) {
			closer = substr(line, i, RLENGTH)
			gsub(/\[/, "]", closer)
			mode = 2
			i = i + RLENGTH
			continue
		}
		code = code c
		i++
	}
}

# Check every use of library table `lib` on the cleaned line: only members in
# the set ok[] are allowed, and the table may not be used bare.
function members(lib, ok, list,    rest, re, seg, p, after, name) {
	rest = code
	re = pre lib "([^A-Za-z0-9_]|$)"
	while (match(rest, re)) {
		seg = substr(rest, RSTART, RLENGTH)
		p = RSTART + index(seg, lib) - 1
		after = substr(rest, p + length(lib))
		if (match(after, /^[ \t]*\.[ \t]*[A-Za-z_][A-Za-z0-9_]*/)) {
			name = substr(after, 1, RLENGTH)
			gsub(/[ \t.]/, "", name)
			if (!(name in ok)) report(lib "." name " is not allowed (only " list ")")
			rest = substr(after, RLENGTH + 1)
		} else {
			report("bare use of the " lib " table (aliasing it would hide banned functions)")
			rest = after
		}
	}
}

BEGIN {
	split("sqrt floor ceil abs min max huge frexp ldexp", tmp, " ")
	for (k in tmp) math_ok[tmp[k]] = 1
	split("byte", tmp2, " ")
	for (k in tmp2) string_ok[tmp2[k]] = 1
	split("sort insert remove concat", tmp3, " ")
	for (k in tmp3) table_ok[tmp3[k]] = 1
	pre = "(^|[^A-Za-z0-9_.:])"
	require_re = pre "require([^A-Za-z0-9_]|$)"
	if (MODE == "strict") {
		allowed_require = "^match\\.sim\\.[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)*$"
		require_rule = "sim files may only require match.sim.* modules"
	} else {
		allowed_require = "^match\\.(sim|config)\\.[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)*$"
		require_rule = "the match library may only require match.sim.* and match.config.* here"
	}
}

FNR == 1 { mode = 0; closer = "" }

{
	raw = $0
	sub(/\r$/, "", raw)
	trimmed = raw
	sub(/^[ \t]+/, "", trimmed)
	scan(raw)

	if (MODE == "strict") {
		if (index(code, "^") > 0) report("the ^ operator is banned: write x * x")
		if (code ~ /:[ \t]*format[ \t]*\(/) report("string formatting is not allowed in sim logic")
		if (code ~ /""[ \t]*[-+*\/%]/ || code ~ /[-+*\/%][ \t]*""/) report("arithmetic on a string literal (string to number conversion) is not allowed")
		members("math", math_ok, "sqrt floor ceil abs min max huge frexp ldexp")
		members("string", string_ok, "byte")
		members("table", table_ok, "sort insert remove concat")
	}

	nreq = 0
	rest = code
	while (match(rest, require_re)) {
		seg = substr(rest, RSTART, RLENGTH)
		p = RSTART + index(seg, "require") - 1
		rest = substr(rest, p + 7)
		nreq++
	}
	if (nreq != literal_requires) report("require must be called directly with a literal \"match.*\" string")
}
' "$@" >>"$out"

	# The bytecode pass: every global access and banned operator, by line.
	luajit - "$mode" "$@" >>"$out" <<'LUA'
local mode = arg[1]
local ok_util, jutil = pcall(require, "jit.util")
local ok_def, vmdef = pcall(require, "jit.vmdef")
if not (ok_util and ok_def) then
	io.stderr:write("check_sim_purity: this luajit has no jit.util / jit.vmdef (needed for the bytecode pass)\n")
	os.exit(2)
end
local funcinfo, funcbc, funck = jutil.funcinfo, jutil.funcbc, jutil.funck
local bcnames = vmdef.bcnames
local band, shr = bit.band, bit.rshift

local function set(names)
	local t = {}
	for name in names:gmatch("%S+") do
		t[name] = true
	end
	return t
end

local READ, MARKED
if mode == "strict" then
	READ = set("math require type ipairs select error assert string table")
	MARKED = set("pairs next")
else
	READ = set("math require type ipairs pairs next select error assert string table setmetatable getmetatable tostring tonumber rawget rawset rawequal unpack pcall")
	MARKED = {}
end

for i = 2, #arg do
	local path = arg[i]
	local lines = {}
	for text in io.lines(path) do
		lines[#lines + 1] = text
	end
	local reported = {}
	local function report(line, msg)
		local key = line .. ":" .. msg
		if not reported[key] then
			reported[key] = true
			local src = (lines[line] or ""):gsub("^%s+", ""):gsub("\r$", "")
			io.write(string.format("%s:%d: %s\n    %s\n", path, line, msg, src))
		end
	end
	local chunk, err = loadfile(path)
	if not chunk then
		io.write(string.format("%s:1: does not compile: %s\n    \n", path, tostring(err)))
	else
		local function walk(fn)
			for pc = 1, 1000000000 do
				local ins = funcbc(fn, pc)
				if not ins then
					break
				end
				local op = band(ins, 0xff)
				local name = bcnames:sub(op * 6 + 1, op * 6 + 6):gsub("%s+$", "")
				if name == "GGET" or name == "GSET" then
					local global = funck(fn, -shr(ins, 16) - 1)
					local line = funcinfo(fn, pc).currentline
					if name == "GSET" then
						report(line, "write to the global '" .. tostring(global) .. "' (missing `local`? globals are hidden state)")
					elseif MARKED[global] then
						if not (lines[line] or ""):match("%-%-[ \t]*purity:sorted[ \t\r]*$") then
							report(line, global .. " needs sorted keys and a trailing  -- purity:sorted  comment (prefer ipairs or numeric for)")
						end
					elseif not READ[global] then
						report(line, "the global '" .. tostring(global) .. "' is not allowed here (engine, os/io, conversion and metatable functions are all banned)")
					end
				elseif mode == "strict" and name == "CAT" then
					report(funcinfo(fn, pc).currentline, "the .. operator is not allowed in the sim (it converts numbers to strings)")
				elseif mode == "strict" and name == "POW" then
					report(funcinfo(fn, pc).currentline, "the ^ operator is banned: write x * x")
				end
			end
			for n = -1, -1000000000, -1 do
				local k = funck(fn, n)
				if k == nil then
					break
				end
				if type(k) == "proto" then
					walk(k)
				end
			end
		end
		walk(chunk)
	end
end
os.exit(0)
LUA
	local lua_status=$?
	if [ "$lua_status" -ne 0 ]; then
		echo "check_sim_purity: the bytecode pass could not run" >&2
		exit 2
	fi

	# a violation seen by both the text and the bytecode check is printed once
	if [ -s "$out" ]; then
		awk 'NR % 2 == 1 { head = $0; next } { key = head; if (!(key in seen)) { seen[key] = 1; print head; print $0 } }' "$out"
		return 1
	fi
	return 0
}

# count_report FILE NFILES LABEL : summary line for a failed pass
summary() {
	local out="$1" nfiles="$2" label="$3"
	local count bad
	count=$(awk 'NR % 2 == 1 { split($0, a, ":"); k = a[1] ":" a[2] ":" $0; if (!(k in s)) { s[k] = 1; n++ } } END { print n + 0 }' "$out")
	bad=$(awk 'NR % 2 == 1 { split($0, a, ":"); if (!(a[1] in s)) { s[a[1]] = 1; n++ } } END { print n + 0 }' "$out")
	echo "check_sim_purity: ${label}${count} violation(s) in ${bad} of ${nfiles} file(s)"
}

mode="strict"
DIR=""
if [ "${1:-}" = "--boundary" ]; then
	mode="boundary"
	DIR="${2:-}"
	if [ -z "$DIR" ]; then
		echo "usage: check_sim_purity.sh --boundary directory" >&2
		exit 2
	fi
elif [ -n "${1:-}" ]; then
	DIR="$1"
fi

status=0

if [ -n "$DIR" ]; then
	# one explicit directory, one pass
	if [ ! -d "$DIR" ]; then
		echo "check_sim_purity: not a directory: $DIR" >&2
		exit 2
	fi
	files=()
	while IFS= read -r f; do files+=("$f"); done < <(list_lua "$DIR")
	if [ "${#files[@]}" -eq 0 ]; then
		echo "check_sim_purity: no .lua files under $DIR" >&2
		exit 2
	fi
	if run_pass "$mode" "${files[@]}"; then
		echo "check_sim_purity: OK (${#files[@]} files)"
	else
		summary "$TMP/$mode.txt" "${#files[@]}" ""
		status=1
	fi
	exit "$status"
fi

# default: the real simulation, then the rest of the library boundary
sim=()
while IFS= read -r f; do sim+=("$f"); done < <(list_lua "$ROOT/match/sim")
if [ "${#sim[@]}" -eq 0 ]; then
	echo "check_sim_purity: no .lua files under $ROOT/match/sim" >&2
	exit 2
fi
boundary=("$ROOT/match/api.lua")
while IFS= read -r f; do boundary+=("$f"); done < <(list_lua "$ROOT/match/config")

if run_pass strict "${sim[@]}"; then
	echo "check_sim_purity: OK (${#sim[@]} files)"
else
	summary "$TMP/strict.txt" "${#sim[@]}" ""
	status=1
fi
if run_pass boundary "${boundary[@]}"; then
	echo "check_sim_purity: boundary OK (${#boundary[@]} files: match/api.lua and match/config)"
else
	summary "$TMP/boundary.txt" "${#boundary[@]}" "boundary: "
	status=1
fi
exit "$status"
