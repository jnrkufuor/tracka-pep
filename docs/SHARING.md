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
- **Everything ("Take back all approvals"):** all of the above, and the
  account is private again. Training, Pep and the library keep working.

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

**What this means after a "no":** nobody can open the card, its videos or its
photo, or see the posts, from that moment. A video player that had
**already loaded** a storage link before the "no" can keep playing it until
that link expires: **five minutes at most**. And anything someone downloaded,
recorded or screenshotted before can't be called back; the guardian page says
so.

### Investigation: closing the last five minutes (before public launch)

| Option | How | Closes the window? | Cost |
|---|---|---|---|
| A. Shorter links | 60 s instead of 300 s | To 1 minute | Long videos may stop mid-play; more redirects |
| B. Stream through Tracka | the API reads from storage and streams each byte range after its own check | Yes, per request | All video traffic through the API: bandwidth and cost |
| C. CDN with signed cookies / tokens | a CDN in front of storage checks a short token Tracka can refuse to renew; some CDNs support revocation lists | Yes, within the CDN's check interval | A CDN account and setup |
| D. Per-player storage keys | move a player's media to a new key on revoke | Old links 404 at once | A copy per revoke; more moving parts |

Recommendation: **C** for launch (it also makes video faster in Ghana), with
**A** as a cheap interim step if launch comes first. Not done in Stage 5
because it needs a provider decision.

## Not built (and not pretended)

- **No SMS provider yet.** Texts go to the `sms_outbox` table (sms.py). The
  app says plainly that nothing has been sent and doesn't offer "Send
  again". Under-18 sign-up stays paused in public (D1); the self-confirm tick
  works only for listed testers.
- **No contact service.** The card says contact goes through the guardian
  for under-18s; there is no form or inbox behind it.
- **The guardian page** is served by the API as a small web page
  (`/g/{code}`), because guardians may not have the app. It shows only the
  child's name, age group and region, never videos, reviews, training or
  health.
