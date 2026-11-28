"""Register one shared PTR with the private Avahi daemon used by the veth probe."""

import time

import dbus


def main():
    bus = dbus.SystemBus()
    server = dbus.Interface(bus.get_object("org.freedesktop.Avahi", "/"), "org.freedesktop.Avahi.Server")
    group = dbus.Interface(
        bus.get_object("org.freedesktop.Avahi", server.EntryGroupNew()),
        "org.freedesktop.Avahi.EntryGroup",
    )
    # DNS wire-format PTR RDATA. Avahi owns UDP serialization and transmission.
    target = b"\x06target\x0b_mdavdirect\x04_tcp\x05local\x00"
    group.AddRecord(-1, 0, 0, "_mdavdirect._tcp.local", 1, 12, 120, dbus.ByteArray(target))
    group.Commit()
    try:
        time.sleep(12)
    finally:
        group.Free()


if __name__ == "__main__":
    main()
