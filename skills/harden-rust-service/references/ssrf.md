# Outbound requests to user URLs (SSRF)

Mothtrap sends alerts to webhook URLs that admins enter. The first plan ported only the address check of the PHP app. The review found that `HTTP_PROXY`, DNS rebinding and redirects each skip such a check. These are the rules that the fix used.

## Rules

1. Parse the URL with `url::Url`. Allow only `https` (and `http` if you must). Refuse a URL with a user name or a password.
2. If the integration has a known host (Slack, Discord), require its prefix.
3. Resolve the host with a timeout (for example 5 seconds) on `tokio::net::lookup_host`.
4. Refuse the URL if **any** resolved address is blocked. Check IPv4 addresses inside IPv6 forms (mapped `::ffff:0:0/96`, NAT64 `64:ff9b::/96`, 6to4 `2002::/16`) with the IPv4 rules.
5. Pin the connection to the checked address. Do not let the client resolve the name again.
6. Turn off proxies. A proxy resolves the name again and skips the pin.
7. Turn off redirects. A redirect answer is a failed send.
8. Set a total timeout and a connect timeout.
9. Read at most a small, fixed number of bytes of the response.
10. Show the user a fixed failure sentence and the status code, not the remote body.

## Blocked ranges

Always blocked: `0.0.0.0/8`, `127.0.0.0/8`, `169.254.0.0/16` (link-local and cloud metadata), `192.0.0.0/24`, `224.0.0.0/4`, `240.0.0.0/4`, `::/128`, `::1/128`, `fe80::/10`, `fec0::/10`, `ff00::/8`, `fd00:ec2::254/128` (AWS IPv6 metadata).

Blocked unless an explicit setting allows private targets: `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10` (CGNAT), `fc00::/7`.

If you allow private targets, document that an admin can then scan the private network through the "test" button, because it shows the status code.

## A pinned reqwest client

```rust
use std::net::SocketAddr;
use std::time::Duration;

use reqwest::redirect::Policy;

const TIMEOUT: Duration = Duration::from_secs(10);

pub fn pinned_client(host: &str, checked: SocketAddr) -> reqwest::Result<reqwest::Client> {
    reqwest::Client::builder()
        .no_proxy()
        .redirect(Policy::none())
        .timeout(TIMEOUT)
        .connect_timeout(TIMEOUT)
        .resolve(host, checked)
        .build()
}
```

`resolve` overrides DNS for that one host name. For a client that must never ask the system resolver, implement `reqwest::dns::Resolve` and pass it with `dns_resolver`. Then a host that you did not check gets an error.

## Tests

- A table test of `is_blocked` with the edge of each range (`172.31.255.255` blocked, `172.32.0.0` allowed).
- Text that is not an address is blocked.
- A host that resolves to one public and one private address is refused.
- A redirect answer is a failure.
- With `HTTP_PROXY` set in a child process, the request still goes to the pinned address.
