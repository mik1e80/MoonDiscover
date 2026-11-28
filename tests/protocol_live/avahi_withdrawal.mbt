///|
fn avahi_ptr_only(bytes : Bytes, records : Array[@wire.Record]) -> Bool {
  records.length() == 1 &&
  bytes.length() >= 12 &&
  bytes[4:12].to_owned() == b"\x00\x00\x00\x01\x00\x00\x00\x00" &&
  records[0].section is @wire.Answer &&
  records[0].ttl == 120U &&
  avahi_direct_ptr(records, avahi_followup_target, false)
}

///|
fn avahi_withdrawal_record(records : Array[@wire.Record]) -> Bool {
  avahi_direct_ptr(records, avahi_followup_target, true) &&
  records.any(r => {
    r.ttl == 0U &&
    r.name.to_presentation() == avahi_followup_target &&
    r.data is @wire.Srv(_, _, _, _)
  })
}

///|
async fn avahi_ptr_source(ip : UInt32, marker : String) -> Json {
  let monitor = @native.MulticastSocket::open(ip)
  defer monitor.close()
  @fs.write_file(marker, "")
  let stop = @native.monotonic_ms() + 8000L
  while @native.monotonic_ms() < stop {
    if monitor.receive(timeout_ms=20) is Some(packet) &&
      avahi_ptr_only(
        packet.bytes,
        avahi_direct_records(packet, ip, monitor.interface_index),
      ) {
      return avahi_packet_observation(packet, @native.monotonic_ms())
    }
  }
  fail("independent Avahi interface did not emit a standalone PTR")
}

///|
async fn avahi_withdrawal_tx(
  ip : UInt32,
  mode : String,
  prefix : String,
) -> Json {
  let socket = @native.MulticastSocket::open(ip)
  defer socket.close()
  let observed : Map[String, Json] = Map([])
  @fs.write_file(prefix + ".ready", "")
  let stop = @native.monotonic_ms() + 17000L
  while @native.monotonic_ms() < stop {
    guard socket.receive(timeout_ms=20) is Some(packet) else { continue }
    let records = avahi_direct_records(packet, ip, socket.interface_index)
    let now = @native.monotonic_ms()
    if avahi_direct_ptr(records, avahi_followup_target, false) {
      if !observed.contains("initial") {
        observed["initial"] = avahi_packet_observation(packet, now)
      } else if mode != "ptr-reorder" &&
        !observed.contains("delayed") &&
        @fs.exists(prefix + ".armed") &&
        (if mode == "ptr-only" {
          avahi_ptr_only(packet.bytes, records)
        } else {
          avahi_positive_srv(records)
        }) {
        observed["delayed"] = avahi_packet_observation(packet, now)
        @fs.write_file(prefix + ".delayed", "")
      }
    } else if !observed.contains("goodbye") && avahi_withdrawal_record(records) {
      observed["goodbye"] = avahi_packet_observation(packet, now)
      @fs.write_file(prefix + ".goodbye", "")
    }
    if (mode == "ptr-reorder" || observed.contains("delayed")) &&
      observed.contains("goodbye") {
      return Json::object(observed)
    }
  }
  fail(
    "Avahi did not transmit the expected positive response and full goodbye: \{mode} \{Repr(observed.keys().collect())}",
  )
}

///|
async fn avahi_withdrawal_rx(
  ip : UInt32,
  peer : UInt32,
  mode : String,
  prefix : String,
) -> Json {
  let ptr_only = mode == "ptr-only" || mode == "ptr-reorder"
  let monitor = @native.MulticastSocket::open(ip)
  defer monitor.close()
  let browser = @native.Browser::open(ip, seed=Some(31U))
  defer browser.close()
  let _ = browser.browse(@model.DnsName::parse("_mdavdirect._tcp.local."))
  let observed : Map[String, Json] = Map([])
  let mut goodbye_at = -1L
  let mut last_goodbye = -1L
  let mut positive_at = -1L
  let mut removed_at = -1L
  let mut seen_again = false
  let mut resolved_again = false
  let mut ready = false
  @fs.write_file(prefix + ".ready", "")
  let stop = @native.monotonic_ms() + 17000L
  while @native.monotonic_ms() < stop {
    if monitor.receive(timeout_ms=10) is Some(packet) {
      let source = if mode == "ptr-reorder" && packet.source_ipv4 == 0xc6336416U {
        packet.source_ipv4
      } else {
        peer
      }
      let records = avahi_direct_records(
        packet,
        source,
        monitor.interface_index,
      )
      let now = @native.monotonic_ms()
      if avahi_direct_ptr(records, avahi_followup_target, true) {
        last_goodbye = now
        if goodbye_at < 0L && avahi_withdrawal_record(records) {
          goodbye_at = now
          observed["goodbye"] = avahi_packet_observation(packet, now)
        }
      } else if avahi_direct_ptr(records, avahi_followup_target, false) {
        if !observed.contains("initial") {
          observed["initial"] = avahi_packet_observation(packet, now)
        } else if goodbye_at >= 0L && positive_at < 0L {
          guard (if ptr_only {
            avahi_ptr_only(packet.bytes, records) &&
            (mode != "ptr-reorder" || source == 0xc6336416U)
          } else {
            avahi_positive_srv(records)
          }) else {
            fail(
              "unexpected contents of the first positive response after goodbye",
            )
          }
          positive_at = now
          observed["delayed"] = avahi_packet_observation(packet, now)
        }
      }
    }
    let events = browser.poll(timeout_ms=0)
    let now = @native.monotonic_ms()
    let complete = avahi_direct_complete(browser, avahi_followup_target)
    if !ready && complete {
      ready = true
      @fs.write_file(prefix + ".resolved", "")
    }
    for event in events {
      match event {
        @engine.Removed(s, "goodbye") if s.instance.to_presentation() ==
          avahi_followup_target => {
          if ptr_only {
            fail(
              "PTR-only response did not preserve instance visibility: first goodbye=\{goodbye_at}, last goodbye=\{last_goodbye}, late positive=\{positive_at}",
            )
          }
          guard goodbye_at >= 0L && positive_at < 0L else {
            fail(
              "target was not removed before the delayed positive announcement",
            )
          }
          removed_at = now
        }
        @engine.Seen(s) if removed_at >= 0L &&
          s.instance.to_presentation() == avahi_followup_target =>
          seen_again = true
        @engine.Resolved(s) if removed_at >= 0L &&
          s.instance.to_presentation() == avahi_followup_target =>
          resolved_again = true
        _ => ()
      }
    }
    if ptr_only && goodbye_at >= 0L && now - last_goodbye > 1150L {
      guard ready &&
        positive_at > last_goodbye &&
        positive_at - last_goodbye < 1000L &&
        browser
        .snapshots()
        .any(s => {
          s.instance.to_presentation() == avahi_followup_target &&
          s.port is None &&
          !s.complete
        }) else {
        fail(
          "PTR-only response did not preserve the instance as incomplete past goodbye grace",
        )
      }
      return {
        "observed": Json::object(observed),
        "delayed_records": 1,
        "positive_after_last_goodbye_ms": (positive_at - last_goodbye).to_double(),
        "visible_through_ms": (now - last_goodbye).to_double(),
        "instance_retained": true,
        "complete_after_grace": false,
      }
    }
    if mode == "late-full" && seen_again && resolved_again && complete {
      guard ready &&
        goodbye_at >= 0L &&
        removed_at - last_goodbye >= 995L &&
        positive_at > removed_at &&
        positive_at - last_goodbye > 1000L else {
        fail("rediscovery did not follow the end of goodbye grace")
      }
      return {
        "observed": Json::object(observed),
        "removed_after_last_goodbye_ms": (removed_at - last_goodbye).to_double(),
        "positive_after_last_goodbye_ms": (positive_at - last_goodbye).to_double(),
        "seen_again": true,
        "resolved_again": true,
      }
    }
  }
  fail(
    "Avahi withdrawal timed out: \{mode}, initial=\{ready}, goodbye=\{goodbye_at}, positive=\{positive_at}, removed=\{removed_at}, seen=\{seen_again}, resolved=\{resolved_again}",
  )
}
