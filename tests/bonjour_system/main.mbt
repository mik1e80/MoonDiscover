///|
async fn main {
  let args = @env.args()
  guard args.length() == 3 else {
    fail("usage: bonjour_system <interface-ipv4> <dns-sd executable>")
  }
  let interface_address = @socket.Addr::parse(args[1] + ":0")
  guard !interface_address.is_ipv6() else { fail("IPv4 required") }
  let multicast = @socket.Addr::parse("224.0.0.251:5353")
  let receiver = @socket.UdpServer::multicast(
    multicast,
    interface_addr=interface_address,
  )
  defer receiver.close()
  let label = "MoonDiscover-System-Bonjour"
  let service_type = "_md-system._tcp"
  let service = @dnssd.DnsName::parse(service_type + ".local.")
  let instance = @dnssd.DnsName::parse(label + "." + service.to_presentation())
  let engine = @dnssd.Engine::new()
  let scope = "system-bonjour-ipv4"
  let _ = engine.browse(service, scope, 0L)
  let report = @async.with_task_group(group => {
    let publisher = @process.spawn(
      group,
      args[2],
      ["-R", label, service_type, "local.", "18425", "fixture=moondiscover"],
      no_wait=true,
    )
    defer publisher.cancel()
    let buffer = FixedArray::make(9000, b'\x00')
    let observation = @async.with_timeout_opt(12000, () => {
      let mut response_count = 0
      for ;; {
        let (length, peer) = receiver.recvfrom(buffer)
        if length < 12 ||
          (buffer[2].to_int() & 0x80) == 0 ||
          peer.port() != 5353 ||
          peer.ip() != interface_address.ip() {
          continue
        }
        response_count += 1
        let packet = Bytes::makei(length, index => buffer[index])
        engine.ingest(packet, scope, response_count.to_int64())
        for snapshot in engine.snapshots() {
          if snapshot.instance.canonical_key() == instance.canonical_key() &&
            snapshot.complete &&
            snapshot.port == Some(18425) &&
            snapshot.txt is Some(txt) &&
            txt.entries().contains(b"fixture=moondiscover") {
            return Json::object({
              "passed": Json(true),
              "source_port": Json(peer.port()),
              "response_packets": Json(response_count),
              "service": @dnssd.snapshot_json(snapshot),
            })
          }
        }
      }
    })
    guard observation is Some(result) else {
      fail(
        "the system Bonjour publisher did not produce a complete IPv4 multicast observation",
      )
    }
    result
  })
  println(report.stringify())
}
