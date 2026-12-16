# Sharing, guardians and revocation (Stage 5)

What Tracka shows outside a player's own account, who decides it, and how
fast a "no" takes effect. UX spec v1.1 §12, §13 and decisions D1, D2.

## Who decides

| Capability | Adult | Under 18 |
|---|---|---|
| Post to Pitchside | the player | the guardian's `post` yes, then the player's choice |
| Share the player card | the player | the guardian's `share_card` yes, then the player turns the link on |
| Show up in search | the player (`findable`) | the guardian's `search` yes and `findable` |
| Football games near you | the player | the guardian's `games` yes |
| Photo on the shared card | only if the player switches it on | never |
| Direct messages | none exist | none exist |

The three sharing permissions are independent: `PATCH /v1/g/{code}/permissions`
changes each one on its own, and a yes to one never turns on another
(`tests/test_stage5_sharing.py::test_three_permissions_are_independent_and_start_closed`).
Missing or unclear state counts as no (`guardian.allowed`).

Each permission has one of six states, shown to the guardian and the player:
`not_asked`, `pending`, `expired` (no answer in 7 days = no), `granted`,
`declined`, `revoked` (`guardian.kind_status`).

## Where it's enforced

Every check is on the server, on every request. The app hides buttons too,
but that's convenience, not protection.

| Surface | Check |
|---|---|
| `POST /v1/posts` | `pitchside.can_post` (guardian + moderation) |
| Feed, saved posts, player pages | the author's `can_post`, again, for every post shown |
| Search | `pitchside.findable` |
| `PUT /v1/card/link` | `card.can_share` |
| `GET /v1/c/{token}` and `/c/{token}` | link on, `can_share`, card not hidden (Explore) |
| Card media `GET /v1/c/{token}/media/{video}/{video,thumb}` | all of the above, clips switched on, video still in the portfolio |
| Card photo `GET /v1/c/{token}/photo` | all of the above, adult, photo switched on |
| Guardian routes `/v1/g/{code}/...` | a session from a code texted to the guardian's phone, for that child only |

## When a permission is taken back

- **Posting:** new posts are refused (403). Existing posts disappear at once
  from every feed, every saved list and the player's page; they stay in the
  player's private library. Nothing is deleted.
- **Card sharing:** the link answers "This profile is unavailable" at once,
  and so do its media and photo routes. The link is also switched off, so a
  later yes doesn't quietly reopen an old link: the player turns it on again.
- **Search:** the player drops out of results at once.
- **"Turn off all sharing"** (guardian page, Stage 6): posting, card sharing,
  search and games all go to "no" with the effects above. **The account
  stays approved**: the player keeps uploading privately, training and using
  Pep, and can ask again for any single permission.
- **"Withdraw consent for the account"** is a different, bigger step: all of
  the above *and* account consent is withdrawn, so the account goes back to
  private mode (no uploads, posting, sharing or search) until a parent or
  guardian approves again. Nothing is deleted. Both buttons ask for
  confirmation and say which one they are.
- **Deleting the account** is a third thing and asks the guardian to type the
  child's first name before it goes ahead.

Unknown, rotated, switched-off, revoked and hidden links all get the same
neutral answer: no name, no picture, no hint whether the player exists.

## Media links (D2) and the remaining limitation

Videos and photos live in object storage. The app and the card page get
**presigned links**: a URL with a signature and an expiry that storage
checks by itself, without asking Tracka.

- Feed media links now last **five minutes** (they were one hour).
- Shared-card media no longer hands out storage links in the page at all.
  The card contains Tracka addresses (`/v1/c/{token}/media/...`); each
  request re-checks the permission and only then redirects to a fresh
  five-minute storage link.

**What this means after a "no", precisely:**

1. *Stopped at once (server-enforced):* every Tracka address. The card page,
   its media and photo routes, the feed, search, saved lists and the
   player's page are re-checked on every request and answer "unavailable"
   or leave the player out from the next request on.
2. *Up to five minutes:* a storage link that was **already handed out**
   before the "no" stays valid until its signature expires (300 s). Storage
   checks the signature itself and never asks Tracka, so Tracka cannot cut
   it short. This covers a video already playing, a feed item already
   loaded on someone's phone, or a link copied out of the page in that time.
3. *Until the viewer closes it:* a picture or video frame that a viewer's
   app or browser already downloaded stays on that screen and in that
   app's memory cache until it is scrolled away, the app is restarted or
   the cache is cleared. Tracka can't reach into someone else's device.
   (Tracka's own pages send `Cache-Control: no-store`; storage links are
   not cached by Tracka, but a viewer's device may still keep a copy.)
4. *Never:* anything already downloaded, screen-recorded, screenshotted or
   re-uploaded elsewhere. The guardian page says so in plain words.

These limits have not been measured on real devices or networks (Stage 6
QA ran automated tests only).

### Investigation: closing the last five minutes (before public launch)

| Option | How | Closes the window? | Cost |
|---|---|---|---|
| A. Shorter links | 60 s instead of 300 s | To 1 minute | Long videos may stop mid-play; more redirects |
| B. Stream through Tracka | the API reads from storage and streams each byte range after its own check | Yes, per request | All video traffic through the API: bandwidth and cost |
| C. CDN with signed cookies / tokens | a CDN in front of storage checks a short token Tracka can refuse to renew; some CDNs support revocation lists | Shortens it to the token lifetime. **Not immediate on its own**: edge caches, token lifetime, revocation-list propagation and the viewer's own device cache (point 3) all still apply | A CDN account and setup |
| D. Per-player storage keys | move a player's media to a new key on revoke | Old links 404 at once | A copy per revoke; more moving parts |

Recommendation: **C** for launch (it also makes video faster in Ghana), with
**A** as a cheap interim step if launch comes first. Adopting a CDN does not
by itself guarantee immediate revocation: the guarantee is only "Tracka
addresses stop at once; already-issued tokens stop within their lifetime",
and the actual figure must be measured with the chosen provider before
anyone promises it to parents. Points 3 and 4 above can't be closed by any
option. Not done in Stage 5
because it needs a provider decision.

## Not built (and not pretended)

- **No SMS provider yet.** Texts go to the `sms_outbox` table (sms.py). The
  app says plainly that nothing has been sent and doesn't offer "Send
  again". Under-18 sign-up stays paused in public (D1); the self-confirm tick
  works only for listed testers.
- **No contact service.** There is no form, inbox or relay to reach a
  player or a guardian. Every screen now says so plainly ("no way to
  contact them through Tracka") instead of promising that contact "goes
  through the guardian". When a contact service exists, the wording and
  its safeguarding policy change together.
- **The guardian page** is served by the API as a small web page
  (`/g/{code}`), because guardians may not have the app. It shows only the
  child's name, age group and region, never videos, reviews, training or
  health.

## Who can consent (Stage 6)

- **Only a parent or legal guardian** can give account-level consent. The
  guardian page offers *Parent* and *Legal guardian* only and says a coach
  should ask the parent or guardian. The server refuses (422) an account
  "yes" from a relation that isn't `parent` or `guardian`, and a text reply
  "YES" from such a contact gets a polite refusal text and changes nothing.
- A **coach** can still be the player's contact for team days in the app;
  that never makes them a guardian.
- Accounts approved before Stage 6 by a contact recorded as "coach" now
  read as **pending** and need a parent or guardian.

## Games for under-18s (Stage 6 decision)

Joining and organising are separate. With the guardian's *games* yes, an
under-18 can **join** a game someone else has put on. **Putting a game on**
(choosing a pitch and time and inviting strangers) is adults-only for now:
the server answers 403 and the app says "Under 18: you can join games, not
put them on". `GET /v1/games` returns `canJoin` and `canHost` separately.
A separate *host* permission can be added later if the policy allows it.

## Guardian page security (Stage 6 checks)

| Control | Value | Test |
|---|---|---|
| Session after a code | 24 hours, then the code again | `test_guardian_sessions_expire_after_a_day` |
| Wrong code tries | 5, then the code is dead | `test_codes_run_out_after_five_wrong_tries_and_ten_minutes` |
| Code lifetime | 10 minutes | same |
| Codes per child per day | 5, then 429 | `test_at_most_five_codes_a_day` |
| Resend wait | 60 s | Stage 5 tests |
| Unanswered requests | expire after 7 days | `test_an_unanswered_request_expires_after_seven_days` |
| Without a session | every change answers 401; the page shows only first name and masked phone | `test_unauthorised_guardian_requests_are_refused` |
| A player's login | is not a guardian session | same |

**Open:** looking up a link code (`GET /v1/g/{code}`) has no rate limit yet.
Codes are 4 characters from 24 letters/digits (≈330,000), and a hit shows
only a first name and a masked phone, but per-IP limiting should be added
at the gateway before launch.
