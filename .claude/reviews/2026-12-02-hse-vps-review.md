# HSE refuses the prod VPS: cause and options

2026-12-02. Read-only investigation; nothing was changed in the repo or on the VPS, and nothing was written on the VPS.

## Recommendation

Ask HSE to allow the VPS (draft note below), and until they answer, scrape HSE from the dev machine at home and move the rows to prod. Don't build an egress proxy unless HSE agrees to it.

## Cause

**HSE's Azure Front Door WAF policy on the two register hosts refuses the VPS by its source address. Nothing about the request itself matters.** Confidence: high.

What the tests show:

- **Every path on both register hosts is refused**, not only the APIs: `/`, `/robots.txt` and `/api/...` on `convictions.hse.gov.uk`, and `/` on `notices.hse.gov.uk`, all answer 403 with the same 1,484-byte Front Door page ("Service unavailable. The request is blocked.").
- **The request's shape makes no difference.** HTTP/2 or HTTP/1.1 (Req's real protocol), with or without `Accept: application/json`, user agent `req/0.7.5` or curl's own: all 403. IPv4 and IPv6 were already known to behave the same.
- **It isn't the rate.** The first request after three hours of silence was refused, as was every one after it, six seconds apart.
- **It isn't all of HSE.** `www.hse.gov.uk` answers the VPS 200. That host is on Cloudflare; the two registers are on Azure Front Door (`p101-prod-itf-acs-afd-ep-regsconv-…` and `…-regsnoti-…` on `azurefd.net`), so they have their own WAF policy.
- **The same requests from home succeed**: the API, `/` and `/robots.txt` all answer 200 with user agent `req/0.7.5`.

The two vantage points differ in two ways at once, and I can't separate them from here:

| | VPS | Home |
|---|---|---|
| Network | Hetzner, AS24940 (`46.224.0.0/15`, `2a01:4f8::/32`, netname `CLOUD-NBG1`) | Vodafone UK, AS5378 |
| Country | Germany | UK |
| Front Door edge that answered | Frankfurt (`FRA` in the reference) | London (`LON`) |

So the rule is one of these, and all three are address-based:

1. a geo rule (UK only, or a list of allowed countries);
2. a block on hosting-provider ranges, or on Hetzner specifically;
3. Microsoft's managed bot rules, which block addresses on its threat-intelligence list.

Telling them apart needs a UK datacenter address or a non-UK home address, and I had neither without using a proxy. Front Door's block page is the same for all three. HSE can settle it in a minute: the `x-azure-ref` value identifies the request in their WAF log, which names the rule that matched.

Not checked: whether the block is recent. The Wayback Machine was offline, so I couldn't see whether outside crawlers have ever been served.

## Public information

- **No open-data route exists for this data.** I found no data.gov.uk dataset, bulk download or documented API for HSE's convictions or notices. HSE's two datasets on data.gov.uk are unrelated (dangerous-goods prohibition notices issued by other bodies, and fatal injury statistics).
- **The JSON APIs are undocumented.** They're the back end of HSE's Angular register apps, with no keys and no published allow-list process.
- **Re-use is licensed.** HSE's pages say "All content is available under the Open Government Licence v3.0, except where otherwise stated", and the copyright page lists no exclusion for the registers.
- **`convictions.hse.gov.uk/robots.txt`** disallows `/case-results/`, `/breach-results/`, `/details/` and `/defendant-details/` for all crawlers (and names GPTBot, OAI-SearchBot and ClaudeBot). It doesn't mention `/api/`. Our client only calls `/api/`, so it doesn't break the file's letter, but HSE plainly doesn't want record pages crawled. That's worth knowing before writing to them.
- **A temporary notices spreadsheet** is published at `https://www.hse.gov.uk/enforce/assets/docs/temporary-register-notices-new.xlsx` (313 KB, updated November 2026). It holds notices missing from the main register while HSE does "technical updates". It's on `www`, which the VPS can reach, but it's a supplement, not the register.
- **No technical contact is published.** The routes are the "Report a problem with this page" link on the register pages, the "Ask us about health and safety" form (`https://www.hse.gov.uk/contact/ask-us-about-health-and-safety.htm`), and a written FOI request to an HSE office. The copyright page has two email addresses for re-use enquiries, but they're obfuscated and I couldn't read them; open `https://www.hse.gov.uk/help/copyright.htm` in a browser to get them.

## Options, ranked

### 1. Ask HSE to allow the VPS (recommended, start now)

- **What:** send the note below, with the error references, asking them to allow `46.224.29.187` and `2a01:4f8:1c1a:63d5::/64`, or to say which access route they'd prefer.
- **Cost:** an hour. No code.
- **Risk:** slow or no answer, since there's no technical contact. They may refuse. Writing also draws attention to the scraping, and they could tighten the rules for the home route too. I think that's a risk worth taking: a service built on their data is better off with their knowledge.
- **Note:** an allow-list entry ties prod to this address. A move of server would need a new request.

### 2. Scrape HSE at home, load into prod (recommended as the interim)

- **What:** run HSE scrapes in dev on the home connection, as now, and move the HSE rows into prod's `workbench`. The other eight regulators scrape from prod as planned.
- **Cost:** a design decision and some tooling for the transfer (which rows, how conflicts with prod's `workbench` are handled, how often). I haven't designed this. It also makes the dev machine part of production's data path, so HSE freshness depends on someone running it.
- **Risk:** low with HSE. It's an ordinary UK connection reading a public register at 3 seconds a request, which HSE serves today. It's honest only as long as it stays that: a scrape at home, then a data transfer. Routing prod's live requests through the home connection would be a proxy around the block, which is option 5.
- **Unblocks 8d:** yes, if 8d can accept HSE arriving by transfer.

### 3. Ask HSE for the data in bulk

- **What:** a re-use request for periodic extracts of both registers, under the Open Government Licence, or under the Re-use of Public Sector Information Regulations 2015. I believe those regulations give public bodies 20 working days to answer a re-use request, but I didn't verify that today.
- **Cost:** a letter, then a new importer for whatever format they offer.
- **Risk:** weeks, and likely a one-off file, not a feed. Combine it with option 1 in the same note as the alternative.

### 4. Move the HSE scraper to a UK host

- **What:** run only the HSE scrape from a UK-located server.
- **Cost:** a second host to run and pay for. Hetzner has no UK region.
- **Risk:** it works only if the rule is geographic. If the rule targets hosting ranges, it fails, and trying one provider after another until one gets through is evasion. Don't do this before HSE says what the rule is.

### 5. Egress proxy (the session doc's third option): not recommended

Sending prod's requests out through another address exists only to get round the block. It's evasion unless HSE has agreed to that address, in which case it's option 1 with extra parts.

## Draft note to HSE

> **Subject: Public registers of convictions and notices: access blocked from our server (Azure Front Door 403)**
>
> Hello,
>
> I run Sertantai Enforcement, a service that brings together published UK regulatory enforcement data. It reads HSE's public registers of convictions and enforcement notices, re-used under the Open Government Licence v3.0.
>
> Since we moved our production server, every request from it to `convictions.hse.gov.uk` and `notices.hse.gov.uk` is answered with a 403 from Azure Front Door: "Service unavailable. The request is blocked." The same requests from a UK home connection succeed, and `www.hse.gov.uk` answers the server normally, so I believe a firewall rule on the two register sites is refusing the server's address.
>
> The details:
>
> - **Our server:** `46.224.29.187` and `2a01:4f8:1c1a:63d5::1` (Hetzner, Germany).
> - **Error references (2 December 2026, UTC):**
>   - `20261202T194141Z-r18b67ffc78tz97lhC1FRAcbzg0000003a9000000000210w` (convictions)
>   - `20261202T194205Z-175ffcfd496hvtm2hC1FRAb8nc0000002d30000000004f04` (notices)
> - **What we request:** the search and detail calls the register pages themselves make (for example `/api/GetCaseSearchResults` and `/api/GetNotices`), one at a time, at least 3 seconds apart, identified by the user agent `req/0.7.5`. A daily run reads only the newest pages.
>
> Could you either:
>
> 1. allow those addresses through the firewall for the two register sites; or
> 2. tell me the access route you'd prefer for re-use of the register data, such as a periodic extract?
>
> I'm happy to change the user agent to one that names the service and gives a contact address, to lower the request rate, or to run at times that suit you.
>
> Thank you,
> Jason [surname, organisation, email]

Two things to check before sending:

- **The daily volume.** I wrote "reads only the newest pages" from the client's design (10 results a page, newest first), not from a measured run. Put the real figure in.
- **The user agent offer.** `req/0.7.5` doesn't say who we are. A named agent with a contact address is the normal courtesy, and offering it costs nothing. It needs a code change in `lib/ehs_enforcement/scraping/hse/api.ex`, and a check that Front Door serves it from home.

## Requests made

Limits: 8 of 15 used from the VPS, 3 of 5 from the local machine. All GETs, at least 6 seconds apart, no retries.

The API URL in every case: `https://convictions.hse.gov.uk/api/GetCaseSearchResults?timeframe=current&defendant=&caseSummary=&caseNumber=&location=&localAuthority=&industry=&mainActivity=&fatality=&region=&page=1&includeTotal=1`

### From the VPS (`sertantai-hz`, curl 8.5.0)

| # | UTC | URL | Headers | Status | Body | `x-azure-ref` |
|---|---|---|---|---|---|---|
| 1 | 19:41:41 | API | UA `req/0.7.5`, HTTP/2 | 403 | Front Door block page, 1,484 bytes | `20261202T194141Z-r18b67ffc78tz97lhC1FRAcbzg0000003a9000000000210w` |
| 2 | 19:41:47 | API | UA `req/0.7.5`, HTTP/1.1 | 403 | same | `20261202T194147Z-r18b67ffc78ngwh5hC1FRAe3u80000003a90000000002a23` |
| 3 | 19:41:53 | API | UA `req/0.7.5`, `Accept: application/json` | 403 | same | `20261202T194153Z-r18b67ffc78g9slnhC1FRAe4f80000002vb000000000rg2h` |
| 4 | 19:41:59 | `https://convictions.hse.gov.uk/` | UA `req/0.7.5` | 403 | same | `20261202T194159Z-r18b67ffc78vvk4thC1FRAqtb800000039g00000000023em` |
| 5 | 19:42:05 | `https://notices.hse.gov.uk/` | UA `req/0.7.5` | 403 | same | `20261202T194205Z-175ffcfd496hvtm2hC1FRAb8nc0000002d30000000004f04` |
| 6 | 19:42:11 | `https://www.hse.gov.uk/` | UA `req/0.7.5` | 200 | HSE's home page, `server: cloudflare`, `cf-ray …-FRA` | n/a |
| 7 | 19:44:10 | `https://convictions.hse.gov.uk/robots.txt` | UA `req/0.7.5` | 403 | block page | `20261202T194410Z-1558f5d47d4d9frghC1FRAvce80000002tqg00000000azve` |
| 8 | 19:44:16 | API | curl's own default UA | 403 | block page | `20261202T194416Z-1558f5d47d45l9tjhC1FRArtvw0000002tw000000000m878` |

Request 8 used curl's real agent, as one honest variation, to see whether the rule keys on `req/`. It doesn't.

Requests 7 and 8 connected over IPv6 (`2603:1061:14:64::1`). My output for 1 to 6 cut off the line that shows the address family, so I don't know which they used.

### From the local machine (Vodafone UK, curl)

| # | UTC | URL | Headers | Status | Body |
|---|---|---|---|---|---|
| 1 | 19:42:27 | API | UA `req/0.7.5` | 200 | JSON, `"totalRows":220`; `x-azure-ref …hC1LON…` |
| 2 | 19:44:02 | `https://convictions.hse.gov.uk/robots.txt` | UA `req/0.7.5` | 200 | the robots file described above |
| 3 | 19:44:08 | `https://convictions.hse.gov.uk/` | UA `req/0.7.5` | 200 | the Angular shell (`<title>ConvictionsClient</title>`, 676 bytes) |

The two downloaded files are in `/tmp/claude-1000/-var-home-jason-Desktop-sertantai-enforcement/dbe7bbb0-a876-4337-98a1-298472700be0/scratchpad/hse-dl/`.

### Other lookups

- **DNS and whois**, locally and on the VPS: no HTTP to HSE.
- **Six page reads of `www.hse.gov.uk`** through the web-fetch tool, which fetches from Anthropic's servers, not from the VPS or the local machine: the two "find a…" register pages, the copyright page, two contact pages and the temporary-register page. All were served.
- **One read of data.gov.uk**, and four web searches.
- **Wayback Machine** capture history for both register hosts: the archive was offline, so no result.

## Sources

- https://www.hse.gov.uk/enforce/convictions.htm
- https://www.hse.gov.uk/enforce/find-a-conviction.htm
- https://www.hse.gov.uk/enforce/find-an-improvement-or-prohibition-notice.htm
- https://www.hse.gov.uk/enforce/temporary-register-notices.htm
- https://www.hse.gov.uk/help/copyright.htm
- https://www.hse.gov.uk/contact/index.htm
- https://www.data.gov.uk/search?q=enforcement+notices&filters%5Bpublisher%5D=Health+and+Safety+Executive
- https://learn.microsoft.com/azure/web-application-firewall/afds/waf-front-door-tuning
- https://learn.microsoft.com/azure/web-application-firewall/afds/waf-front-door-drs
