///|
fn ipv4_mdns_payload(packet : Bytes) -> Bytes? {
  guard packet.length() >= 40 && packet[0].to_int() >> 4 == 4 else {
    return None
  }
  let udp = (packet[0].to_int() & 15) * 4
  guard udp >= 20 &&
    udp + 20 <= packet.length() &&
    packet[9] == b'\x11' &&
    packet[16:20].to_owned() == b"\xe0\x00\x00\xfb" &&
    packet[udp:udp + 4].to_owned() == b"\x14\xe9\x14\xe9" else {
    return None
  }
  let length = packet[udp + 4].to_int() * 256 + packet[udp + 5].to_int()
  let dns = udp + 8
  guard length >= 20 &&
    udp + length <= packet.length() &&
    (packet[dns + 2].to_int() & 0x80) != 0 else {
    return None
  }
  Some(packet[dns:udp + length].to_owned())
}

///|
async fn main {
  let args = @env.args()
  guard args.length() == 2 else {
    fail("usage: bonjour_system <tcpdump -n -x text>")
  }
  let service = @dnssd.DnsName::parse("_md-system._tcp.local.")
  let instance = @dnssd.DnsName::parse(
    "MoonDiscover-System-Bonjour." + service.to_presentation(),
  ).canonical_key()
  let scope = "system-bonjour-ipv4"
  let engine = @dnssd.Engine::new()
  let _ = engine.browse(service, scope, 0L)
  let mut hex = StringBuilder()
  let packets : Array[Bytes] = []
  for raw in @fs.read_file(args[1]).text().split("\n") {
    let line = raw.trim().to_owned()
    if line.has_prefix("0x") && line.length() > 7 {
      for char in line[7:] {
        if char != ' ' && char != '\t' {
          hex.write_char(char)
        }
      }
    } else if hex.to_string() != "" {
      packets.push(@model.bytes_from_hex(hex.to_string()))
      hex = StringBuilder()
    }
  }
  if hex.to_string() != "" {
    packets.push(@model.bytes_from_hex(hex.to_string()))
  }
  let mut responses = 0
  let mut match_result : Json? = None
  for packet in packets {
    guard ipv4_mdns_payload(packet) is Some(payload) else { continue }
    responses += 1
    engine.ingest(payload, scope, responses.to_int64())
    for snapshot in engine.snapshots() {
      if snapshot.instance.canonical_key() == instance &&
        snapshot.complete &&
        snapshot.port == Some(18425) &&
        snapshot.addresses.any(a => a.length() == 4) &&
        snapshot.txt is Some(txt) &&
        txt.entries().contains(b"fixture=moondiscover") {
        match_result = Some(@dnssd.snapshot_json(snapshot))
      }
    }
  }
  guard match_result is Some(snapshot) else {
    fail(
      "system Bonjour snapshot did not resolve from captured IPv4 multicast; frames=\{packets.length()} responses=\{responses}",
    )
  }
  println(
    Json::object({
      "passed": Json(true),
      "source_port": Json(5353),
      "captured_frames": Json(packets.length()),
      "response_packets": Json(responses),
      "service": snapshot,
    }).stringify(),
  )
}
