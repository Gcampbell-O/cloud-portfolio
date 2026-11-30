# Network Security: Hub-Spoke with Azure Firewall and an Application Gateway WAF

Two layers of network protection, each tested by attacking it and proven from the logs:

- **Part A, outbound:** a hub-spoke network where **all** spoke traffic is forced through **Azure Firewall**, which allows one approved website and denies everything else.
- **Part B, inbound:** an **Application Gateway WAF** in front of a web app, rolled out **Detection → Prevention**, blocking SQL injection and cross-site scripting.

| Control | Layer | Job |
|---|---|---|
| **NSG** | L3–4, per subnet/NIC | Allow/deny by IP, port and protocol |
| **Azure Firewall** | L3–7, central in the hub | Stateful, FQDN-aware rules for egress and east-west traffic, plus threat intelligence |
| **WAF** | L7, on Application Gateway | Inspects inbound HTTP(S) requests for attacks (OWASP rules) |

---

## Part A: hub-spoke with Azure Firewall (forced egress)

### What I built
| Resource | Detail |
|---|---|
| Hub VNet `10.0.0.0/16` | `AzureFirewallSubnet` /26 and `AzureFirewallManagementSubnet` /26 (exact names required; the Basic tier needs the management subnet and a second public IP) |
| Spoke VNet `10.1.0.0/16` | `snet-workload` /24 with a test VM: **no public IP**, tested with Run Command |
| VNet peering | Both directions, with `allow-forwarded-traffic` so the spoke accepts traffic passing *through* the firewall |
| Azure Firewall **Basic** + firewall policy | Private IP `10.0.1.4` |
| Route table on the spoke subnet | `0.0.0.0/0 → VirtualAppliance 10.0.1.4`, a user-defined route forcing all egress through the firewall |
| Application rule | Spoke → `www.microsoft.com` (HTTP/HTTPS) only. Everything else hits the **default deny** |
| Diagnostic setting | Firewall logs to Log Analytics, resource-specific tables (`AZFWApplicationRule`) |

### Proof 1: the route is really in effect
Effective routes on the VM's network interface:

| Prefix | Next hop | State | Source |
|---|---|---|---|
| 0.0.0.0/0 | Internet | **Invalid** | Default |
| 0.0.0.0/0 | VirtualAppliance 10.0.1.4 | **Active** | User |

Azure's default internet route is overridden by the user route to the firewall.

### Proof 2: allowed vs denied, from inside the VM
```
--- microsoft (https) ---   200
--- google (http) ---       Action: Deny. Reason: No rule matched. Proceeding with default action.
--- google (https) ---      000 (connection reset)
```
Over HTTP, the firewall answers with its own deny page. Over HTTPS, it can't inject a page into encrypted traffic, so it reads the destination name from the TLS handshake (**SNI**), matches it against the rules and resets the connection. Seeing *inside* HTTPS requires TLS inspection (the Premium tier).

### Proof 3: the firewall's own logs (KQL)
```kql
AZFWApplicationRule
| summarize Hits = count() by Fqdn, Action, Rule
```
| Fqdn | Action | Rule | Hits |
|---|---|---|---|
| www.microsoft.com | Allow | allow-microsoft | 1 |
| www.google.com | Deny | default action | 2 |
| api.snapcraft.io | Deny | default action | 15 |
| entropy.ubuntu.com | Deny | default action | 1 |
| md-….blob.storage.azure.net | Deny | default action | 18 |

**The finding I didn't plan for:** deny-by-default also blocked the VM's **own** traffic: Ubuntu's update service (`api.snapcraft.io`), a startup service (`entropy.ubuntu.com`) and an Azure Storage endpoint used by the VM agent. Blocking update traffic means **no security patches**, so the firewall would end up *creating* risk. In production, I'd review the deny logs first, then explicitly allow required dependencies with **FQDN tags** (such as `WindowsUpdate`) or specific update FQDNs, scoped to the subnets that need them.

---

## Part B: Application Gateway WAF (Detection → Prevention)

### What I built
| Resource | Detail |
|---|---|
| Backend | App Service (Linux, F1). Placed in **centralus** because the F1 quota in eastus2 was 0 |
| Application Gateway **WAF_v2** | Its own VNet and dedicated subnet, a public frontend on port 80, HTTPS to the backend |
| WAF policy | **OWASP CRS 3.2**, request body inspection on |
| Diagnostic setting | `ApplicationGatewayFirewallLog` + `ApplicationGatewayAccessLog` to Log Analytics |

### Ticket: backend Unhealthy (the classic App Gateway 502)
Backend health showed **Unhealthy**: *"The Common Name of the leaf certificate presented by the backend server does not match the Probe or Backend Setting hostname."* App Service presents a `*.azurewebsites.net` certificate, but the gateway wasn't sending the app's hostname. Users would have seen **502 Bad Gateway**.

**Fix:** enable *pick host name from backend address* in the HTTP settings, and add a custom health probe that uses the hostname from those settings. Backend health → **Healthy**.

### The test
| Request | Detection mode | Prevention mode |
|---|---|---|
| Normal visit `/` | 200 | **200** |
| SQL injection `?id=1' OR '1'='1` | 200 (logged, not blocked) | **403** |
| XSS `?q=<script>alert(1)</script>` | 200 (logged, not blocked) | **403** |

- **Detection is the WAF's equivalent of Azure Policy's *Audit*:** see what *would* be blocked and tune any false positives before enforcing. A WAF that blocks real users hurts the business as much as an attack.
- **The normal visit staying at 200** is as important as the attacks getting 403.
- **How CRS 3.2 decides:** each matching rule adds to the request's *anomaly score*. When the score crosses the threshold, rule **949110** logs the request (Detection) or blocks it (Prevention).

### WAF logs (KQL)
```kql
AGWFirewallLogs
| summarize Hits = count() by Action, RuleId, Message
```
Prevention-mode run: one normal request, one SQL injection, one XSS.

| Action | Rule | Hits | Message |
|---|---|---|---|
| Matched | 942130 | 2 | SQL Injection Attack: SQL Tautology Detected |
| Matched | 942100 | 1 | SQL Injection Attack Detected via libinjection |
| Matched | 942180, 942330, 942370, 942390 | 1 each | SQL authentication bypass / classic SQL injection probing |
| Matched | 941100 | 1 | XSS Attack Detected via libinjection |
| Matched | 941110 | 1 | XSS Filter, Category 1: Script Tag Vector |
| Matched | 941160, 941320 | 1 each | HTML injection / HTML tag handler |
| **Blocked** | **949110** | 1 | **Inbound Anomaly Score Exceeded (Total Score: 33)**: the SQL injection |
| **Blocked** | **949110** | 1 | **Inbound Anomaly Score Exceeded (Total Score: 28)**: the XSS |
| Matched | 920350 | 3 | Host header is a numeric IP address |

**Reading it:**
- **Anomaly scoring at work.** No single rule blocked anything. Several SQL injection rules matched and added up to a score of **33**, and the XSS rules to **28**, well past the threshold, so **949110 blocked both**.
- **Rule 920350 matched all three requests, including the normal one.** I was browsing by IP address instead of a hostname, which this rule flags. On its own it scored too low to block, so the normal visit still got 200. With a real domain name it wouldn't fire, but it's the kind of match you review in Detection mode before enforcing.

**The access log** confirms the user-facing outcome: `/` → **200**, then the two attacks → **403**, all from my client IP. (The query strings are stripped from this log's `RequestUri`; the firewall log above shows what matched.)

### Two more lessons from the logs
- **Log delivery has a startup gap.** The first attacks landed within minutes of creating the diagnostic setting and were never captured. The Activity Log timeline (setting created 18:47, first logged request 18:56) showed why, so I repeated the tests once logging was live.
- **Public endpoints get scanned immediately.** The first request ever logged wasn't mine: an automated scanner (139.135.x.x) probing `/HNAP1/`, a known router vulnerability, minutes after the gateway went public.

---

## Lessons across both parts
- **Observe, then enforce:** WAF Detection → Prevention, firewall deny logs → allow dependencies → enforce. It's the same pattern as Policy Audit → Deny.
- **Two independent proofs beat one:** the route table says where traffic *should* go, and the firewall logs prove it *actually* went there.
- **Configuration propagates:** a WAF mode change and a new diagnostic setting both took minutes to apply. Test after the change is live, not seconds after saving it.
- **Quota isn't capacity:** `QuotaExceeded` (limit 0) for a VM family and for App Service F1. `az vm list-usage` showed which families had headroom; switching region or size beat waiting on a quota request.

## Cost and teardown
Azure Firewall Basic (~1 hour) and Application Gateway WAF_v2 (~2 hours), each torn down the same day and confirmed gone: **about $2–3 in total.**
