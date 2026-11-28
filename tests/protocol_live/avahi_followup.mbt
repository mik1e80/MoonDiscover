///|
let avahi_followup_target : String = "target._mdavdirect._tcp.local."

///|
fn avahi_positive_srv(records : Array[@wire.Record]) -> Bool raise {
  let mut found = false
  for r in records {
    if r.ttl > 0U &&
      r.name.to_presentation() == avahi_followup_target &&
      r.data is @wire.Srv(_, _, 18424, _) {
      guard r.ttl == 120U && r.cache_flush else {
        fail("expected original Avahi 120-second cache-flush SRV")
      }
      found = true
    }
  }
  found
}

///|
fn avahi_srv_question(
  packet : @native.Datagram,
  peer : UInt32,
  index : Int32,
) -> Bool {
  guard packet.source_ipv4 == peer &&
    packet.source_port == 5353 &&
    packet.interface_index == index &&
    packet.destination_ipv4 == 0xe00000fbU else {
    return false
  }
  let message = @wire.decode(packet.bytes) catch { _ => return false }
  (message.flags & 0x8000) == 0 &&
  message.questions.any(q => {
    q.name.to_presentation() == avahi_followup_target &&
    q.rr_type == 33 &&
    q.rr_class == 1 &&
    !q.unicast_response
  })
}

///|
fn avahi_packet_observation(packet : @native.Datagram, now : Int64) -> Json {
  { "at_ms": now.to_double(), "udp_hex": @model.bytes_hex(packet.bytes) }
}

///|
async fn avahi_followup_tx(
  ip : UInt32,
  peer : UInt32,
  mode : String,
  prefix : String,
) -> Json {
  if mode == "ptr-only" || mode == "ptr-reorder" || mode == "late-full" {
    return avahi_withdrawal_tx(ip, mode, prefix)
  }
  let socket = @native.MulticastSocket::open(ip)
  defer socket.close()
  let observed : Map[String, Json] = Map([])
  let mut first_positive = -1L
  let mut query_at = -1L
  @fs.write_file(prefix + ".ready", "")
  let stop = @native.monotonic_ms() + 145000L
  while @native.monotonic_ms() < stop {
    guard socket.receive(timeout_ms=20) is Some(packet) else { continue }
    let now = @native.monotonic_ms()
    let records = avahi_direct_records(packet, ip, socket.interface_index)
    if mode == "rescue" {
      if avahi_direct_ptr(records, avahi_followup_target, false) {
        if !observed.contains("initial") {
          observed["initial"] = avahi_packet_observation(packet, now)
        } else if !observed.contains("delayed") && @fs.exists(prefix + ".armed") {
          observed["delayed"] = avahi_packet_observation(packet, now)
          @fs.write_file(prefix + ".delayed", "")
        }
      } else if observed.contains("delayed") &&
        avahi_direct_ptr(records, avahi_followup_target, true) {
        observed["goodbye"] = avahi_packet_observation(packet, now)
        return Json::object(observed)
      }
      continue
    }
    if avahi_positive_srv(records) {
      if first_positive < 0L {
        first_positive = now
        observed["initial_srv"] = avahi_packet_observation(packet, now)
      }
      if query_at >= 0L {
        observed["answer"] = avahi_packet_observation(packet, now)
        return Json::object(observed)
      }
    } else if first_positive >= 0L &&
      now - first_positive >= 90000L &&
      query_at < 0L &&
      avahi_srv_question(packet, peer, socket.interface_index) {
      query_at = now
      observed["browser_srv_query"] = avahi_packet_observation(packet, now)
    }
  }
  fail(
    "Avahi follow-up sender observations timed out: \{mode} \{Repr(observed.keys().collect())}",
  )
}

///|
async fn avahi_followup_rx(
  ip : UInt32,
  peer : UInt32,
  mode : String,
  prefix : String,
) -> Json {
  if mode == "ptr-only" || mode == "ptr-reorder" || mode == "late-full" {
    return avahi_withdrawal_rx(ip, peer, mode, prefix)
  }
  let monitor = @native.MulticastSocket::open(ip)
  defer monitor.close()
  let browser = @native.Browser::open(ip, seed=Some(31U))
  defer browser.close()
  let _ = browser.browse(@model.DnsName::parse("_mdavdirect._tcp.local."))
  let observed : Map[String, Json] = Map([])
  let mut goodbye_at = -1L
  let mut goodbye_packets = 0
  let mut delayed_at = -1L
  let mut last_srv = -1L
  let mut before_refresh = -1L
  let mut answer_at = -1L
  let mut expired_at = -1L
  let mut expiry_elapsed = -1L
  let mut was_complete = false
  @fs.write_file(prefix + ".ready", "")
  let stop = @native.monotonic_ms() + 145000L
  while @native.monotonic_ms() < stop {
    if monitor.receive(timeout_ms=10) is Some(packet) {
      let now = @native.monotonic_ms()
      let records = avahi_direct_records(packet, peer, monitor.interface_index)
      if mode == "rescue" {
        if avahi_direct_ptr(records, avahi_followup_target, true) {
          goodbye_packets += 1
          goodbye_at = now
          if goodbye_packets == 1 {
            observed["goodbye"] = avahi_packet_observation(packet, now)
          }
        } else if avahi_direct_ptr(records, avahi_followup_target, false) {
          if goodbye_at >= 0L && delayed_at < 0L {
            delayed_at = now
            observed["delayed"] = avahi_packet_observation(packet, now)
          } else if !observed.contains("initial") {
            observed["initial"] = avahi_packet_observation(packet, now)
          }
        }
      } else if avahi_positive_srv(records) {
        let refreshed = mode == "refresh" &&
          last_srv >= 0L &&
          now - last_srv >= 90000L
        if answer_at < 0L && (refreshed || expired_at >= 0L) {
          before_refresh = last_srv
          answer_at = now
          observed["answer"] = avahi_packet_observation(packet, now)
        }
        last_srv = now
      }
    }
    let events = browser.poll(timeout_ms=0)
    let now = @native.monotonic_ms()
    let complete = avahi_direct_complete(browser, avahi_followup_target)
    if !was_complete && complete {
      was_complete = true
      @fs.write_file(prefix + ".resolved", "")
    }
    if mode == "rescue" && goodbye_at >= 0L {
      guard was_complete &&
        complete &&
        !events.any(e => {
          match e {
            @engine.Removed(s, _) | @engine.Unavailable(s, _) =>
              s.instance.to_presentation() == avahi_followup_target
            _ => false
          }
        }) else {
        fail("target lost completeness during the goodbye grace experiment")
      }
      if now - goodbye_at > 1150L {
        guard delayed_at > goodbye_at && delayed_at - goodbye_at < 1000L else {
          fail("same-instance positive PTR did not arrive within goodbye grace")
        }
        return {
          "observed": Json::object(observed),
          "goodbye_packets": goodbye_packets,
          "positive_after_goodbye_ms": (delayed_at - goodbye_at).to_double(),
          "continuously_complete_through_ms": (now - goodbye_at).to_double(),
        }
      }
    }
    if mode == "refresh" && was_complete {
      guard complete else {
        fail("target lost completeness during normal refresh")
      }
      if answer_at >= 0L && now - before_refresh >= 120500L {
        return {
          "observed": Json::object(observed),
          "previous_srv_at_ms": before_refresh.to_double(),
          "refresh_reply_after_previous_srv_ms": (answer_at - before_refresh).to_double(),
          "continuously_complete_through_ms": (now - before_refresh).to_double(),
        }
      }
    }
    if mode == "recover" && was_complete {
      if expired_at < 0L &&
        browser
        .snapshots()
        .any(s => {
          s.instance.to_presentation() == avahi_followup_target &&
          s.port is None &&
          !s.complete
        }) {
        expiry_elapsed = now - last_srv
        guard last_srv >= 0L &&
          expiry_elapsed >= 119950L &&
          expiry_elapsed <= 121000L else {
          fail("SRV did not expire at its original TTL: \{expiry_elapsed} ms")
        }
        expired_at = now
        @fs.write_file(prefix + ".expired", "")
      }
      if expired_at >= 0L && answer_at >= 0L && complete {
        return {
          "observed": Json::object(observed),
          "previous_srv_at_ms": before_refresh.to_double(),
          "unavailable_after_previous_srv_ms": expiry_elapsed.to_double(),
          "resolved_after_expiry_ms": (now - expired_at).to_double(),
          "resolved_again": true,
        }
      }
    }
  }
  fail(
    "Avahi follow-up receiver timed out: \{mode}, resolved=\{was_complete}, last_srv=\{last_srv}, expired=\{expired_at}, answer=\{answer_at}, goodbye=\{goodbye_at}",
  )
}
