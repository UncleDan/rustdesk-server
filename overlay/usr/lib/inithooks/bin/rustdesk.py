#!/usr/bin/python3
"""Set the public host name of the RustDesk server

Option:
    --domain=   unless provided, will ask interactively
                DEFAULT=www.example.com
"""

import getopt
import subprocess
import sys

from libinithooks import inithooks_cache
from libinithooks.dialog_wrapper import Dialog

DEFAULT_DOMAIN = "www.example.com"
TOOL = "/usr/local/sbin/turnkey-rustdesk"


def usage(s=None):
    if s:
        print("Error:", s, file=sys.stderr)
    print("Syntax: %s [options]" % sys.argv[0], file=sys.stderr)
    print(__doc__, file=sys.stderr)
    sys.exit(1)


def set_domain(domain):
    """Return an error message, or an empty string on success."""
    result = subprocess.run([TOOL, "set-domain", domain],
                            capture_output=True, text=True)
    return "" if result.returncode == 0 else result.stderr.strip()


def main():
    try:
        opts, args = getopt.gnu_getopt(sys.argv[1:], "h", ["help", "domain="])
    except getopt.GetoptError as e:
        usage(e)

    domain = ""
    for opt, val in opts:
        if opt in ("-h", "--help"):
            usage()
        elif opt == "--domain":
            domain = val

    if domain:
        if domain == "DEFAULT":
            domain = DEFAULT_DOMAIN
        error = set_domain(domain)
        if error:
            usage(error)
    else:
        d = Dialog("TurnKey Linux - First boot configuration")
        domain = inithooks_cache.read("APP_DOMAIN") or DEFAULT_DOMAIN
        while True:
            domain = d.get_input(
                "RustDesk Domain",
                "Enter the public host name of this RustDesk server.",
                domain)
            error = set_domain(domain)
            if not error:
                break
            d.error(error)

    inithooks_cache.write("APP_DOMAIN", domain)


if __name__ == "__main__":
    main()
