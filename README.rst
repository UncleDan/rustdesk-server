RustDesk - Remote assistance server
===================================

`RustDesk`_ is an open source program for remote assistance. This appliance is
the server that puts the clients in touch with each other, so that they do not
depend on a public one.

`Italiano <README.it.md>`_

This appliance includes all the standard features in `TurnKey Core`_, and on
top of that:

- RustDesk configurations:

   - RustDesk Server 1.1.16: ID server (hbbs) and relay (hbbr), installed from
     the official packages. The checksum is verified.

     **Security note**: RustDesk Server **IS NOT** updated automatically.

   - Only clients that have the public key of the server can use it. The key pair
     is created at first boot.
   - The services run as an unprivileged user.

- Download page and RustDesk over WebSocket on port 443, with nginx.
- Dynamic DNS with the credentials that Confconsole saves for the certificate.
- *Rustdesk* menu in Confconsole (*Advanced*) and ``turnkey-rustdesk`` command.
- SSL support out of the box.

Clients
-------

After the first boot show the settings to enter in the clients, in *Settings*,
*Network*: ID server and key. Leave the other fields empty::

    turnkey-rustdesk info

The files copied to /var/www/rustdesk/download/ are offered on
https://example.com/download/, to anybody.

Network
-------

Forward these ports to the appliance:

============  ========  ============================
Port          Protocol  Use
============  ========  ============================
21115-21117   TCP       NAT test, ID server, relay
21116         UDP       ID server
443           TCP       download page, WebSocket
============  ========  ============================

Do not forward 22, 12321, 21118 and 21119. A web reverse proxy can only handle
port 443: the others need to reach the appliance directly. With Cloudflare the
record must be *DNS only*.

Use Confconsole to get a certificate from Let's Encrypt with DNS-01, then, if the
public address changes, turn on dynamic DNS::

    turnkey-rustdesk ddns on
    turnkey-rustdesk check

Bandwidth
---------

Clients connect **directly** to each other: normally the screen does not go
through the server. The relay is used only when a direct connection is not
possible. The option of RustDesk to use only the relay does the opposite, and is
off (ALWAYS_USE_RELAY=N): keep it off in the clients too.

The relay starts with low limits, in Mbit/s: 4 in all, 3 for a session, 1 for a
session after long heavy use. With a faster line::

    turnkey-rustdesk bandwidth 20 10 4

Key of the server
-----------------

If the key is lost all the clients must be configured again. Keep a copy
**outside the server**; who has it can impersonate the server::

    turnkey-rustdesk backup-key /root/rustdesk-key.tgz
    turnkey-rustdesk restore-key /root/rustdesk-key.tgz

On an existing TurnKey Core 19
------------------------------

Take a snapshot, copy this repository to the server, then as root::

    bash install.sh example.com

It can be run again: settings, web page and key are kept.

Credentials *(passwords set at first boot)*
-------------------------------------------

-  Webmin, SSH: username **root**

TurnKey GNU/Linux and RustDesk are separate projects. This repository is under
GPL-3.0, RustDesk Server is under AGPL-3.0.


.. _RustDesk: https://rustdesk.com/
.. _TurnKey Core: https://www.turnkeylinux.org/core
