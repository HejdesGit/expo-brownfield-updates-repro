# Timing of expo-updates' startup check relative to the crash, from a logcat file.
# Usage: awk -v pid=<pid> -f update-check-timing.awk <logfile>
#   check=            duration of the startup update check (state Check -> CheckComplete*)
#   crashToFallback=  time from the fatal error to "falling back to older update"
#   fallbackAfterDestroy=  yes if the fallback came after ReactHost had reset its ReactContext,
#                          no if the destroy was still running
function ms(t,  a) { split(t, a, /[:.]/); return ((a[1] * 60 + a[2]) * 60 + a[3]) * 1000 + a[4] }
$3 != pid { next }
/Updates state change: Check([^C]|$)/ && !c { c = ms($2) }
/Updates state change: CheckComplete/ && !d { d = ms($2) }
/ErrorRecovery: exception encountered/ && !e { e = ms($2) }
/falling back to older update/ && !f { f = ms($2) }
/Resetting ReactContext ref/ && !r { r = ms($2) }
END {
  printf "check=%s crashToFallback=%s fallbackAfterDestroy=%s\n",
    (c && d) ? (d - c) "ms" : "?", (e && f) ? (f - e) "ms" : "?", (f && r) ? ((f > r) ? "yes" : "no") : "?"
}
