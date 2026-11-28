"""Register one shared PTR with the private Avahi daemon used by the veth probe."""

import socket
import sys
import time

import dbus


def main():
    bus = dbus.SystemBus()
    server = dbus.Interface(bus.get_object("org.freedesktop.Avahi", "/"), "org.freedesktop.Avahi.Server")
    group = dbus.Interface(
        bus.get_object("org.freedesktop.Avahi", server.EntryGroupNew()),
        "org.freedesktop.Avahi.EntryGroup",
    )
    mode = sys.argv[1] if len(sys.argv) > 1 else "ptr"
    interface = socket.if_nametoindex(sys.argv[2]) if len(sys.argv) > 2 else -1
    if mode == "full":
        group.AddAddress(interface, 0, 0, "mdavdirect.local", "198.51.100.20")
        group.AddService(interface, 0, 0, "target", "_mdavdirect._tcp", "local",
                         "mdavdirect.local", 18424,
                         dbus.Array([dbus.ByteArray(b"stage=target")], signature="ay"))
    elif mode == "ptr":
        # DNS wire-format PTR RDATA. Avahi owns UDP serialization and transmission.
        target = b"\x06target\x0b_mdavdirect\x04_tcp\x05local\x00"
        group.AddRecord(interface, 0, 0, "_mdavdirect._tcp.local", 1, 12, 120, dbus.ByteArray(target))
    else:
        raise ValueError("expected full or ptr publication")
    group.Commit()
    try:
        time.sleep(12)
    finally:
        group.Free()


if __name__ == "__main__":
    main()
