#!/usr/bin/env bash
# The playground (playground/, a Defold project): build it, run it, check it, put it on a phone.
#
#   tools/playground.sh build                 build for the desktop (playground/build/default)
#   tools/playground.sh run [engine args]     build, then open the viewer
#                                             e.g. run --config=playground.pose=kick_2 --config=playground.snap=1
#   tools/playground.sh smoke                 build, run 240 frames through every pose and the run
#                                             cycle, and fail unless the engine says SMOKE OK with
#                                             no errors in its log (playground/build/smoke.log)
#   tools/playground.sh web [--port N] [--no-serve] [--debug]
#                                             build for the browser (playground/build/web) and serve
#                                             it on this network: open the address it prints on a
#                                             phone. Settings go in the address: ?pose=cheer_1&run=1
#
# It uses the Defold editor that is installed: its jar is the build tool (bob), its bundled JDK
# runs it, and the desktop engine is unzipped from the same jar into .internal/ (git-ignored).
# DEFOLD_APP=/path/to/Defold.app points it at an editor somewhere else.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$REPO/playground"

fail() {
	echo "playground.sh: $*" >&2
	exit 1
}

config_value() {
	sed -n "s/^$1 = //p" "$DEFOLD_RES/config" 2>/dev/null | head -n 1
}

locate() {
	DEFOLD_APP="${DEFOLD_APP:-/Applications/Defold.app}"
	[[ -d "$DEFOLD_APP" ]] || fail "no Defold editor at $DEFOLD_APP (install Defold 1.14 from https://defold.com/download/, or set DEFOLD_APP)"
	DEFOLD_RES="$DEFOLD_APP/Contents/Resources"
	[[ -d "$DEFOLD_RES" ]] || DEFOLD_RES="$DEFOLD_APP"
	local sha jdk
	sha="$(config_value editor_sha1)"
	jdk="$(config_value jdk)"
	DEFOLD_JAR="$DEFOLD_RES/packages/defold-$sha.jar"
	[[ -n "$sha" && -f "$DEFOLD_JAR" ]] || DEFOLD_JAR="$(ls "$DEFOLD_RES"/packages/defold-*.jar 2>/dev/null | head -n 1 || true)"
	[[ -n "$DEFOLD_JAR" && -f "$DEFOLD_JAR" ]] || fail "no defold-*.jar under $DEFOLD_RES/packages"
	DEFOLD_JAVA="$DEFOLD_RES/packages/${jdk##*/}/bin/java"
	[[ -n "$jdk" && -x "$DEFOLD_JAVA" ]] || DEFOLD_JAVA="$(ls "$DEFOLD_RES"/packages/jdk-*/bin/java 2>/dev/null | head -n 1 || true)"
	[[ -n "$DEFOLD_JAVA" && -x "$DEFOLD_JAVA" ]] || fail "no bundled JDK under $DEFOLD_RES/packages"
	ENGINE_SHA="$(config_value engine_sha1)"
	ENGINE_SHA="${ENGINE_SHA:-unknown}"
}

bob() {
	(cd "$PROJECT" && "$DEFOLD_JAVA" -Djava.awt.headless=true --enable-native-access=ALL-UNNAMED \
		-cp "$DEFOLD_JAR" com.dynamo.bob.Bob --root . "$@")
}

engine() {
	local os arch
	case "$(uname -s)" in Darwin) os=macos ;; Linux) os=linux ;; *) fail "no desktop engine for $(uname -s) here" ;; esac
	case "$(uname -m)" in arm64 | aarch64) arch=arm64 ;; x86_64) arch=x86_64 ;; *) fail "no desktop engine for $(uname -m) here" ;; esac
	ENGINE="$REPO/.internal/engine/$ENGINE_SHA/$arch-$os/dmengine"
	[[ -x "$ENGINE" ]] && return
	mkdir -p "$(dirname "$ENGINE")"
	local entry
	for entry in "_unpack/$arch-$os/bin/dmengine" "libexec/$arch-$os/dmengine"; do
		if unzip -p "$DEFOLD_JAR" "$entry" >"$ENGINE.part" 2>/dev/null && [[ -s "$ENGINE.part" ]]; then
			chmod +x "$ENGINE.part"
			mv -f "$ENGINE.part" "$ENGINE"
			return
		fi
	done
	rm -f "$ENGINE.part"
	fail "no dmengine for $arch-$os inside $DEFOLD_JAR"
}

build() {
	[[ -f "$PROJECT/doll/doll.glb" ]] || fail "playground/doll/doll.glb is missing: run .venv/bin/python tools/export_engine.py"
	bob --variant debug resolve build >&2
}

cmd="${1:-run}"
(($# > 0)) && shift
locate
case "$cmd" in
	build)
		build
		;;
	run)
		build
		engine
		cd "$PROJECT"
		exec "$ENGINE" build/default/game.projectc "$@"
		;;
	smoke)
		build
		engine
		log="$PROJECT/build/smoke.log"
		(cd "$PROJECT" && "$ENGINE" build/default/game.projectc "$@" --config=playground.smoke_frames=240 >"$log" 2>&1) ||
			{ tail -n 20 "$log" >&2; fail "the engine exited with an error (log: $log)"; }
		# (a second engine open at once cannot have the profiler's port: not this build's fault)
		if grep -E "ERROR:|FATAL:|stack traceback:" "$log" | grep -v "Failed to initialize Remotery" >&2; then
			fail "errors in the engine's log ($log)"
		fi
		grep -q "SMOKE OK" "$log" || { tail -n 20 "$log" >&2; fail "the engine never said SMOKE OK (log: $log)"; }
		grep -E "SMOKE OK|CROWD" "$log"
		;;
	web)
		port=8100
		serve=1
		variant=release
		while (($# > 0)); do
			case "$1" in
				--port) port="${2:?--port needs a number}"; shift ;;
				--no-serve) serve=0 ;;
				--debug) variant=debug ;;
				*) fail "web: unknown option $1" ;;
			esac
			shift
		done
		[[ -f "$PROJECT/doll/doll.glb" ]] || fail "playground/doll/doll.glb is missing: run .venv/bin/python tools/export_engine.py"
		# (bob will not bundle into the project's build folder, so it bundles beside it and the page is moved)
		staging="$(mktemp -d "${TMPDIR:-/tmp}/playground_web.XXXXXX")"
		trap 'rm -rf "$staging"' EXIT
		bob --variant "$variant" --archive --platform wasm-web --architectures wasm-web \
			--output build/web-build --bundle-output "$staging/bundle" resolve build bundle >&2
		index="$(find "$staging" -maxdepth 3 -name index.html -print | head -n 1)"
		[[ -n "$index" ]] || fail "bob finished but left no index.html"
		# A phone keeps a page it has seen and may not ask the server for it again for a good
		# while (python's server sends no caching rules). So every build is stamped: each file
		# the page loads is asked for by an address with the stamp in it, and the page asks
		# the server what the latest stamp is each time it opens, and moves to it if it is old.
		stamp="$(date +%s)"
		web="$(dirname "$index")"
		printf '%s\n' "$stamp" > "$web/build.txt"
		STAMP="$stamp" perl -0pi -e '
			my $s = $ENV{STAMP};
			s/var suffix = "";/var suffix = "?b=$s";/ or die "dmloader.js: no archive suffix to stamp\n";
			s/(_pthread\.wasm|_pthread_wasm\.js|(?<=\x27)\.wasm|(?<=\x27)_wasm\.js)\x27;/$1?b=$s\x27;/g;
			s/("[A-Za-z0-9_]+\.wasm)";/$1?b=$s";/g;
		' "$web/dmloader.js"
		grep -q "_wasm.js?b=$stamp" "$web/dmloader.js" || fail "dmloader.js: the engine's address was not stamped"
		STAMP="$stamp" perl -0pi -e '
			my $s = $ENV{STAMP};
			my $check = qq{<script>
		// is this the latest build? (see tools/playground.sh)
		(function () {
			var build = "$s";
			fetch("build.txt?" + Date.now(), { cache: "no-store" }).then(function (r) { return r.text(); }).then(function (t) {
				t = t.trim();
				var u = new URL(location.href);
				if (/^[0-9]+\$/.test(t) && t !== build && u.searchParams.get("b") !== t) {
					u.searchParams.set("b", t);
					location.replace(u.toString());
				}
			}).catch(function () {});
		})();
	</script>
	};
			s/(<script id=\x27engine-loader\x27[^>]*src=")dmloader\.js"/$check$1dmloader.js?b=$s"/ or die "index.html: no loader to stamp\n";
		' "$index"
		rm -rf "$PROJECT/build/web"
		mv "$web" "$PROJECT/build/web"
		rm -rf "$staging"
		trap - EXIT
		echo "playground.sh: the page is in playground/build/web/" >&2
		if ((serve)); then
			ip="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo localhost)"
			echo "playground.sh: open http://$ip:$port/ (this network only; Ctrl+C stops it)" >&2
			exec python3 -m http.server "$port" --directory "$PROJECT/build/web"
		fi
		;;
	*)
		fail "unknown command $cmd (build, run, smoke, web)"
		;;
esac
