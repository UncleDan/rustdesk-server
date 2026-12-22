"""Show and change the RustDesk server settings"""

import subprocess

TITLE = "RustDesk"
TOOL = "/usr/local/sbin/turnkey-rustdesk"


def tool(*args):
    result = subprocess.run([TOOL, *args], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)
    return result.returncode, result.stdout.strip()


def change(*args):
    _, output = tool(*args)
    console.msgbox(TITLE, output or "Done.", autosize=True)


def set_domain():
    ret, domain = console.inputbox(
        TITLE, "Public host name of this server", tool("get", "DOMAIN")[1])
    if ret == "ok":
        change("set-domain", domain)


def set_bandwidth():
    values = []
    for key, label in (
        ("TOTAL_BANDWIDTH", "Whole relay"),
        ("SINGLE_BANDWIDTH", "One session"),
        ("LIMIT_SPEED", "One session after long heavy use"),
    ):
        ret, value = console.inputbox(
            TITLE, f"{label}, in Mbit/s", tool("get", key)[1])
        if ret != "ok":
            return
        values.append(value)
    change("bandwidth", *values)


def run():
    while True:
        ret, choice = console.menu(TITLE, "RustDesk server", [
            ("Client", "Show the settings to enter in the clients"),
            ("Check", "Check services, certificate and DNS"),
            ("Domain", "Set the public host name"),
            ("Bandwidth", "Limit the relay bandwidth"),
            ("DDNS on", "Keep the DNS record on the current public IP"),
            ("DDNS off", "Stop updating the DNS record"),
        ])
        if ret != "ok":
            return
        if choice == "Client":
            change("info")
        elif choice == "Check":
            change("check")
        elif choice == "Domain":
            set_domain()
        elif choice == "Bandwidth":
            set_bandwidth()
        elif choice == "DDNS on":
            change("ddns", "on")
        elif choice == "DDNS off":
            change("ddns", "off")
