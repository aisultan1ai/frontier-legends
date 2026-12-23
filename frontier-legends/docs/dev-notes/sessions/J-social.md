# J: Social — trade, guilds, party polish (step 1: design)

Status: **design only, waiting for the owner's approval through the coordinator.** No code was written, nothing was
done in Studio, and nothing was committed.

**Sources**
- GDD:
  - 2.2: the town is a social hub, with "квартал гильдий" (a guild quarter), a tavern and a plaza for 20–30 people;
  - 11 (economy), 11.3 (player trade in the MVP), 11.4 (auction after release);
  - 12.2 (menus: Trade is in the MVP, Guild is "после релиза");
  - 15.1 (TradingService in the MVP, GuildService and AuctionService "после релиза");
  - 17.2 and 17.3 (saving right after a trade; trade is a synchronous block on two profiles locked by one server).
- Repo:
  - HANDOFF, CONTRACTS (rules, Slice 6), I-dungeon.md (party), session A notes (PlayerDataService, SaveAsync), C-client.md (menus and the compact HUD).
- Code:
  - server: `PlayerDataService`, `EconomyService`, `InventoryService`, `PartyService`, `TravelService:IsStarting`;
  - shared: `Net/init`, `Net/Definitions`, `Util/Validate`, `Data/Balance`, `Data/Items` (`Bound`, Category `Quest`), `Data/Npcs` (`npc_guildmaster_rhea`, Zone "Guild Hall");
  - client: `InputController` keys, `UIController` menus, `PartyPanel`.
- Roblox docs:
  - Native cross-server chat is only the built-in **Global** tab, which Roblox groups automatically. There is **no API for a custom cross-server channel** (for example one per guild).
  - A per-server `TextChannel` with `AddUserAsync` gets filtering, reporting and muting for free.
  - `TextChatService:CanUsersChatAsync`, `CanUserChatAsync` and `GetChatGroupsAsync` exist.

**GDD conflict, flagged.** GDD 12.2 and 15.1 put guilds **after release**, because they need cross-server data. The owner wants them now, so this design keeps **guild v1 small**:
- one DataStore record per guild;
- no guild bank and no shared items;
- nothing in a guild can duplicate items or gold.

The risky parts are deferred (§2.10).

---

## 0. Decisions in one table

| Topic | Proposal |
|---|---|
| Trade scope | Same server, Greenhaven only, inside the town `SafeZone`, both players level ≥ 5 (GDD 11.3). Items, stacks and Gold. **Gems never**. |
| Trade flow | Request → accept → window. Each side has 8 slots + Gold. Flow: **Ready** (offer locked) → both Ready → **Confirm** unlocks 3 s after the last change (GDD 11.3). Both Confirm → atomic swap. |
| Anti-dupe | The server holds both offers, versioned. Confirm carries the version it saw. The commit re-validates everything and swaps in one synchronous block (no yields), then `SaveNow` both. There is a trade receipt in both profiles and an audit log. |
| Guild truth | One DataStore record per guild (`Guilds_v1`), changed only with `UpdateAsync` transforms that re-check permissions against the fresh record. The profile keeps a pointer (`Guild.Id`) that is reconciled on load. |
| Names | Name and tag are text-filtered (`TextService`, broadcast filter) and claimed unique in a `GuildNames_v1` index store. |
| Cross-server | MemoryStore SortedMap per guild for online status. MessagingService: one topic per guild with members on the server, plus one topic per server for directed messages (invites, kicks). |
| Guild chat | v1: a per-server `TextChannel` per guild (native filter, report, mute) plus a cross-server **system feed** and a **"Join their server"** button. Relaying member text across servers is deferred (see Q8). |
| Party polish | Party `TextChannel`, overhead party markers, edge-of-screen arrows to members, and a player context menu (Inspect / Party / Trade / Guild / Add friend). |
| Hub | A **Guild Quarter** in Greenhaven: a registrar desk next to Guildmaster Rhea, a Guild Board, and 6 banner stands showing the guilds present on this server. No private guild hall in v1. |

---

## 1. Player-to-player trade (TradeService, Greenhaven only)

### 1.1 Starting a trade

1. Player A opens the **player menu** on B (§3.4: click or tap B's character, or a row in the Party, Guild or "Players here" lists) and presses **Trade**. That sends `TradeRequest(B.UserId)`.
2. The server checks both A and B:
   - **Profile:** loaded (`PlayerDataService:Get`).
   - **State:** alive, not in combat (`CombatService:IsInCombat`), level ≥ `Trade.MinLevel` (5), inside a `SafeZone` part (`CharacterService:IsInSafeZone`).
   - **Not busy:** not in a trade or an open request, not starting a dungeon (`TravelService:IsStarting`), and not travelling. For travelling, WaystoneService's cast only cancels on its own; the commit re-checks.
   - **Distance:** A within `Trade.StartRange` (15 studs) of B.
   - **B's setting:** B's `Settings.Social.Trades` is true.
   - **Limits:** A's request cooldown to B (`RequestCooldown`, 10 s) has passed, and A has at most 1 open outgoing request.
   - On failure, a `Notify("Message")` names the reason ("Mira is in combat.", "Trading is only possible in town.").
3. B gets `TradeRequested({ TradeId, FromUserId, FromName, ExpiresIn })`. This shows as a popup row, like the party invite: **Accept / Decline**, with a 20 s timeout (`RequestTimeout`).
4. `TradeRespond(tradeId, true)`: the server re-runs step 2 for both players, opens a session, and sends `TradeState` to both. Both clients open the Trade panel, closing any other menu (one menu at a time, GDD 12.3).

**While a session is open**, it is cancelled (nothing moves, toast "Trade cancelled: <reason>") when:
- the two are farther apart than `CancelRange` (30 studs);
- either player leaves the SafeZone, dies, takes or deals damage (`IsInCombat`), or starts a Waystone travel or a dungeon start;
- either player disconnects;
- either player presses Cancel or closes the panel;
- `IdleTimeout` (180 s) passes with no action.

The server checks this every 0.5 s and on every remote.

### 1.2 The trade window (server state machine)

```lua
type Side = {
	Player: Player,
	Items: { string },                 -- guids, order = slot order
	Stacks: { { Id: string, Count: number } },
	Gold: number,
	Ready: boolean,
	Confirmed: boolean,
}
type Session = {
	Id: string,                        -- "trd_" .. 8 hex
	A: Side, B: Side,
	Version: number,                   -- +1 on every change to either offer or either Ready flag
	ConfirmAt: number,                 -- workspace:GetServerTimeNow() when Confirm unlocks (last change + ConfirmDelay)
	State: "Open" | "Committing" | "Done" | "Cancelled",
	LastAction: number,
}
```

| Action | Rule |
|---|---|
| Add an item | `TradeAddItem(tradeId, guid)`: own item, tradeable (§1.3), not already offered, and slots used < `MaxSlots` (8). |
| Add a stack | `TradeAddStack(tradeId, id, count)`: tradeable stack, `count ≤ have`. If the stack is already offered, the count is replaced. It takes one slot. |
| Remove | `TradeRemove(tradeId, slot)`. |
| Gold | `TradeSetGold(tradeId, amount)`: an integer from 0 to own Gold (`MaxGold` caps it). |
| Ready | `TradeReady(tradeId, ready)` locks or unlocks your own offer. You cannot edit while Ready. |
| Any change above | Increments `Version`, clears **both** `Ready` and `Confirmed`, and sets `ConfirmAt = now + ConfirmDelay` (3 s). This is GDD 11.3's "любое изменение сбрасывает оба подтверждения и блокирует кнопку на 3 с". Un-readying counts as a change. |
| Confirm | `TradeConfirm(tradeId, version)`. Accepted only when both sides are Ready, `version == Version`, and `now ≥ ConfirmAt`. A stale version is refused with "The offer changed, check it again." When both have confirmed → commit (§1.4). |
| Cancel | `TradeCancel(tradeId)`, from either side, at any time before the commit. |

**What the panel shows**
- `TradeState` goes to both players after every change.
- The other side's offer is built by the **server** from live data, with each item's Id, Quality, Enhance and Rarity. The client never describes its own items to the other side.
- A slot the other player changed gets a short gold flash and a "Changed" tag, so a last-second swap is visible.

### 1.3 What can be traded

| Thing | Tradeable when |
|---|---|
| Unique item (weapon, later armor) | It exists in the owner's `Inventory.Items`, and `item.Bound ~= true`. It is not equipped (`Loadout.Primary` and `Loadout.Secondary`; also `Armor.*` once armor exists). Starters are Bound. |
| Stack | `Items[id]` exists, `Items[id].Bound ~= true` (for example `potion_xp`), and `Items[id].Category ~= "Quest"` (for example `quest_heart_seed`). |
| Gold | Yes, through EconomyService. |
| Gems | **Never** (GDD 11: "не передаются"). |
| Future flag | Optional `Tradeable = false` on any item or stack def (coordinator, shared data) for later special cases. TradeService honours it now. |

The client greys out untradeable things in the trade panel's inventory list, with the reason ("Bound", "Equipped", "Quest item"). The server is the only judge.

**Capacity check** (each receiver, computed at commit):
`slotsAfter = used − (own items given) − (own stack ids given in full) + (items received) + (received stack ids the receiver will not hold after the trade)`.
It must be ≤ `Inventory.Capacity`. On failure: "Mira's inventory is full." The trade stays open, and both players are un-readied.

### 1.4 Commit: an atomic swap (no yields, GDD 17.3)

`commit(session)` runs inside the handler of the second Confirm, in **one synchronous block**:

1. **Re-validate everything** against live state:
   - both players are still in `Players` and `PlayerDataService:Get` returns their profile (it returns nil once `PlayerRemoving` has run, so a leaver fails here);
   - all of §1.1's session conditions;
   - every offered guid still exists, with the same `Id`, `Quality` and `Enhance` as when it was offered, still not Bound and not equipped;
   - every stack count ≤ have;
   - Gold ≤ balance, and capacity (§1.3).
   - Any failure → back to Open, both un-readied, and a Message saying what changed.
2. `State = "Committing"`.
3. **Take** from both sides:
   - `InventoryService:TakeItem(owner, guid) -> itemCopy` (new, A): it removes the item and returns its fields;
   - `InventoryService:Consume` for stacks;
   - `EconomyService:SpendGold(..., "Trade:" .. id)` for Gold.
4. **Give** to both sides:
   - `InventoryService:PutItem(receiver, itemCopy) -> guid` (new, A): it gets a new guid and keeps `Id`, `Quality`, `Enhance` and `EnhanceFails`, with `Bound = false`;
   - `AddStack` and `AddGold`.
5. If any call in 3–4 returns false, which step 1 makes impossible short of a bug:
   - roll back every change already applied in this block, in reverse order (all of it is in memory);
   - log `[Trade] ROLLBACK`;
   - cancel the trade.
6. Write a receipt into both profiles, `TradeLog` (§4.3): `{ Id, With = userId, At = os.time(), Gave = {...}, Got = {...} }`, keeping the newest `Trade.LogKeep` (20).
7. `PlayerDataService:SaveNow(A)`, `SaveNow(B)`, `Notify("Trade", { Event = "Completed", Text })`, and `TradeState(nil)` to both.
8. Then, outside the block, `task.spawn` writes the audit entry (§1.5).

**Why this cannot duplicate items**
- **One profile each:** both profiles are held by this one server (session lock), and steps 1–6 never yield. No other code, remote or `PlayerRemoving` can run in between.
- **A leaver can't commit:** a player who leaves before step 1 fails it. A player who leaves after step 6 is released with the swapped state in memory, because release writes the current memory.
- **Confirm must see the current offer:** the version check and the 3 s delay stop a confirm against an offer that has changed since the player looked.
- **Items keep their state:** each item carries its own fields and gets a new guid in the receiver's inventory. Nothing references the old guid, and both receipts record the old-to-new guid map for support.

**Remaining risk**
- What it is: a **hard server crash** in the short gap after one player's save lands and before the other's lands. Then one profile has the trade and the other doesn't.
- Why it is accepted (GDD 17.3 says one-server atomicity is enough):
  - the window is about one DataStore write;
  - an exploit can't trigger it on purpose;
  - a crash before both writes reverts both players cleanly.
- How it would show: the receipts and the audit log make a mismatch visible.
- Two mitigations:
  - **Settling:** after a trade, neither player can start another trade or a dungeon teleport until both post-trade saves have returned. `TradeService:IsSettling(player)` is checked by TravelService (I) and by TradeService. It times out after 15 s.
  - **Later ledger** (deferred, only if a mismatch is ever seen): write the trade to a ledger key before the swap, and reconcile on load.

**Disconnects**

| When | Result |
|---|---|
| During the request or an open session | Cancelled, nothing moved. The other player gets a toast. |
| Between the two Confirms | Same as above: the commit never starts. |
| After the commit | Both swaps are already in memory. The leaver's release saves them, and the stayer's `SaveNow` saves theirs. |
| Server shutdown | `BindToClose` saves every profile, so the swap is kept for both. |

### 1.5 Limits, logging, cooldowns

| Limit | Value (Balance.Trade) |
|---|---|
| Minimum level | 5 (GDD 11.3) |
| Start / cancel range | 15 / 30 studs |
| Request timeout / per-target cooldown | 20 s / 10 s |
| Slots per side | 8 |
| Gold per trade | `MaxGold = 1 000 000` (only a sanity cap) |
| Confirm delay after any change | 3 s |
| Idle timeout | 180 s |
| After a completed trade | `CompletedCooldown` 5 s before either can trade again (plus settling) |

- **Logging:**
  - each Gold move goes through EconomyService with reason `Trade:<id>`;
  - one `[Trade]` print line per trade: ids, both offers, old→new guids;
  - an audit DataStore `TradeAudit_v1`, key `<tradeId>`, value as in the receipt plus both user ids. It is written asynchronously, best effort, about 1 write per trade.
  - A trade whose Gold or item value is at least `Trade.LogLargeValue` (10 000) is flagged `LARGE` in the print, for later review. It is never auto-banned (GDD 15.3).
- **No gold tax in v1** (Q3). The auction's 5 % fee is GDD 11.4, later.

---

## 2. Guilds (GuildService)

### 2.1 v1 scope

| In v1 | Deferred (§2.10) |
|---|---|
| Found a guild (cost), name + tag + 2 colours | Guild bank, shared storage |
| Invite (same server and cross-server by username), accept/decline, leave, kick | Guild levels, XP, perks |
| Ranks Leader / Officer / Member; promote, demote, transfer leadership, disband | Guild wars, guild-vs-guild events |
| Roster with online status, server, level and school; "Join their server" | Emblem shapes (needs an owner-approved symbol set) |
| Message of the day (MOTD), guild event log (last 30) | Private instanced guild hall |
| Guild chat channel per server + cross-server system feed | Cross-server relay of member text |
| `[TAG]` above heads, guild colours on the Guild Board and banners | Leader inactivity auto-transfer, rename |

### 2.2 Founding a guild

- **Where:** at the **Guild Registry** desk next to Guildmaster Rhea in the Guild Quarter. A part tagged `GuildRegistrar` gets a prompt "Found a Guild", with `Interaction = "GuildRegistrar"`.
  - This avoids touching E's quest dialog for Rhea.
  - Proximity: `Balance.Interact.Distance`, like the Forge.
- **Requirements:** level ≥ `Guild.CreateLevel` (10), not in a guild, Gold ≥ `Guild.CreateCost` (2500), and the rejoin cooldown is over (§2.4).
- **Name:** 3–20 characters. Letters A–Z/a–z, digits and single spaces; it starts with a letter and has no leading or trailing space.
- **Tag:** 2–4 characters, A–Z and 0–9, stored uppercase.
- **Colours:** two indices into `Guild.Colors` (12 palette colours in the Elegant Dark Fantasy style). Shapes and emblems are deferred, so there is nothing that could read as a cross or another religious symbol.
- **Text filter** (server):
  - `TextService:FilterStringAsync(text, creatorUserId, Enum.TextFilterContext.PublicChat)`, then `:GetNonChatStringForBroadcastAsync()`. The name or tag must come back **unchanged** (no `#`), otherwise "That name isn't allowed."
  - A small `RESERVED` list (roblox, admin, moderator, official, staff, frontier, greenhaven, …) is checked on the normalised name.
  - A filter error (pcall) → "Couldn't check the name, try again."
- **Normalised key:** lowercase, with spaces removed. "Iron Wolves" and "ironwolves" collide on purpose.

**Order (yields are fine here: nothing is spent until the end)**
1. Synchronous checks: level, gold, not in a guild, and not already creating (a per-player `creating` flag).
2. Filter the name and tag (yields).
3. Claim `GuildNames_v1["name_" .. key]` and `["tag_" .. TAG]` with `UpdateAsync`. A claim succeeds only if the key is nil or points to a disbanded guild. The value is the new `guildId`. If the tag claim fails, release the name claim.
4. Create `Guilds_v1["guild_" .. guildId]` with `UpdateAsync`: abort if it exists, retry with a new id.
5. **Synchronous:**
   - re-check the player is still here and still has the Gold;
   - `SpendGold(CreateCost, "GuildCreate:" .. id)`;
   - set `profile.Guild = { Id, JoinedAt }`;
   - `SaveNow`.
   - If this fails (the player left or spent the Gold meanwhile), mark the record `Disbanded` and release both name keys. Nothing was charged.
6. Notify, `GuildState`, and create the chat channel and subscriptions (§2.6, §2.7).

### 2.3 Data layout

```lua
-- DataStore "Guilds_v1", key "guild_<guildId>"   (guildId = "gld_" .. 8 hex; uniqueness enforced by step 4)
GuildRecord = {
	V = 1, Id = "gld_1a2b3c4d", Name = "Iron Wolves", Tag = "IRWF", Colors = { 3, 9 },
	CreatedAt = os.time(), LeaderId = 123,
	Members = { ["123"] = { Rank = "Leader", Name = "Aisu", JoinedAt = 0 }, ... },   -- string keys (DataStore-safe)
	Motd = "", Disbanded = false,
	Rev = 17,                                -- +1 on every write; servers compare it to their cache
	Log = { { At, Kind = "Join"|"Leave"|"Kick"|"Rank"|"Motd"|"Leader", Actor, Target, Extra } }, -- newest 30
}
-- DataStore "GuildNames_v1": "name_<normalised>" -> guildId, "tag_<TAG>" -> guildId
-- Profile (v5): Guild = { Id = "" | guildId, JoinedAt = 0, LeftAt = 0 }   -- pointer only; the record is the truth
```

- **Size:** 30 members × about 90 bytes, plus the log, is under 8 KB (the limit is 4 MB).
- **Writes:** every mutation is one `UpdateAsync(key, transform)`.
  - The transform is pure and non-yielding. It re-checks the rule against the **fresh** record: actor rank, target rank, room, not disbanded, invite still valid. It returns nil to cancel.
  - Concurrent writes from two servers are serialised by DataStore. A losing transform simply re-runs on the new value, so there are no lost updates.
- **Write budget:** guild actions are rare, but one key accepts about 1 write per 6 s.
  - Each server queues writes per guild, one at a time, with 3 retries and backoff. The player sees "Working…" and then the result.
  - Remote rate limits (§4.1) keep it far below the budget.
- **Studio:** when `RunService:IsStudio()`, the store names get the suffix `_studio` (`Guilds_v1_studio`, …), so tests never touch live data. The same goes for `TradeAudit` (Q14).

**Consistency between the record and the profile pointer**

| Case | Handling |
|---|---|
| Join | 1) the record write adds the member; 2) right after it returns, the pointer is set in memory and `SaveNow` runs. Only a hard server crash between 1 and 2 leaves the record listing a player whose pointer is empty. That "orphan" shows in the roster as a member who never comes online; an Officer or the Leader can kick it, and the player can simply be invited again. It is rare and harmless: no items or gold are involved. |
| Load (Hub) | If `Guild.Id ~= ""`: read the record (cached per server). If it is missing, disbanded, or doesn't list the player → clear the pointer, Notify "You are no longer in <Name>.", and set `LeftAt`. If `Guild.Id == ""`: nothing to check. The record is the truth, and on load each player only checks their own pointer. |
| Kicked while offline | The record no longer lists them, so the next load clears the pointer. |
| Kicked while online on another server | The kicker's server publishes `{ Kind = "Kicked", UserId }` to the target's server topic (§2.6). That server clears the pointer, removes them from the channel, and sends Notify. If the message is lost, the next record refresh (every 5 min) catches it. |
| Name changed on Roblox | Member `Name` refreshes on the member's own load (written when it differs; this is cheap). |

### 2.4 Membership and ranks

| Action | Who | Rules |
|---|---|---|
| Invite | Leader, Officer | The target is not in a guild, has `Settings.Social.GuildInvites`, and isn't on cooldown. Room: members + open invites ≤ `MaxMembers`. At most `MaxOpenInvites` (5) per guild. The invite expires in 5 min. |
| Accept / decline | invitee | Accept = a record write that re-checks room and the invite. Declining notifies the inviter. |
| Leave | anyone but the Leader | The Leader must transfer leadership first, or disband if alone. Sets `LeftAt`. |
| Kick | Leader kicks anyone; Officer kicks Members | It is re-checked in the transform against current ranks. |
| Promote / demote | Leader | Member ↔ Officer. At most `MaxOfficers` (5). |
| Transfer leadership | Leader → a member | The old Leader becomes Officer. |
| Disband | Leader | Only with ≤ `DisbandMaxMembers` (1, i.e. alone) in v1, so nobody loses a guild by surprise (Q13). Marks `Disbanded = true` and releases the name and tag keys. There is no refund. |
| Set MOTD | Leader, Officer | Up to 120 characters, filtered like chat (broadcast filter). A filtered result is stored as returned. |
| Rejoin cooldown | — | After leaving or being kicked, `RejoinCooldown` (12 h, from `LeftAt`) passes before joining or founding again (Q11). |

**Invites across servers**
- Each invite lives in MemoryStore HashMap `GuildInvites`: key `"<guildId>:<userId>"`, value `{ FromId, FromName, GuildName, Tag }`, TTL 300 s.
- **Same server:** the invitee gets `GuildInvited` at once.
- **Another server:**
  - The inviter types an exact Roblox username. The server resolves it with `Players:GetUserIdFromNameAsync` in a pcall.
  - It looks the target up in `Presence` (§2.6). If they are online in a Hub, it publishes to their server's topic.
  - If they are offline: "<Name> is offline." No invite is stored (Q9).

### 2.5 Member cap
`Guild.MaxMembers = 30` (Q7). It matches a full Greenhaven server, and the record stays tiny. Guild levels later could raise it.

### 2.6 Cross-server: presence, messages, roster

**Presence**
- MemoryStore SortedMap `GuildOnline_<guildId>`: key = userId string, value = `{ J = game.JobId, M = "Hub"|"Dungeon", L = level, S = school, N = displayName }`, expiration `PresenceTTL` (120 s).
- The member's own server writes it on load and every `PresenceRefresh` (60 s), and removes it on leave.
- A global `Presence` SortedMap (key userId) gives the same data for invites by username. Only players in a guild, or with an open invite to answer, need it. Write it for everyone: it costs about 1 request per minute per player.

**Messages: MessagingService**

| Topic | Who subscribes | Used for |
|---|---|---|
| `G_<guildId>` | every server with ≥ 1 member of that guild online. It subscribes on the first member and unsubscribes on the last. | `{ Kind = "Changed", Rev }` (refresh the cached record), `{ Kind = "Feed", Text }` (system feed lines: "Mira came online", "Tor joined the guild", "MOTD updated") |
| `S_<JobId>` | each server, once | directed messages: `Invite`, `Kicked`, `Disbanded` |

- Messages stay under 1 KB, with only ids and short texts.
- Limits: subscriptions per server (about 20 + 8 × players) and publishes per server (about 150 + 60 × players per minute) are far above this design (about 1 topic per guild present).
- Verify the current numbers at implementation, against the Roblox skill and best-practices tools; this step doesn't open Studio.
- A lost message only delays things until the 5-minute record refresh.

**Roster**
- `GuildRoster()` (a remote, rate 0.2 per second):
  - reads the cached record plus `GuildOnline_<id>:GetRangeAsync(Ascending, 50)`;
  - caches the result per guild per server for 10 s;
  - answers with `GuildRoster(list)`. Each row: `{ UserId, Name, Rank, Online, Here (same JobId), Mode, Level, School, JoinedAt }`.

**"Join their server"**
- In the roster row of an online member in another Hub server, the client sends `GuildJoinServer(userId)`.
- The server checks: the target is online in a Hub, and the requester is out of combat, not trading, not settling, not starting a dungeon, and alive.
- Then, through TravelService (I): `SaveAsync`, then `TeleportAsync(GreenhavenPlaceId, { player }, TeleportOptions { ServerInstanceId = jobId })`.
- If the server is full or gone: "Couldn't join, their server is full."
- This is the main tool for "meeting up" in v1.

### 2.7 Guild chat

- **v1, per server:**
  - GuildService (J) creates one `TextChannel` named `Guild_<guildId>` under `TextChatService` on each server where a member is online, and `AddUserAsync`s each online member.
  - The channel gets Roblox's filtering, reporting, muting and chat-restriction handling, as for any channel.
  - The client turns on `ChannelTabsConfiguration` and gets a **Guild** tab. `/g` (a `TextChatCommand`) switches the input target to the guild channel, and `/s` switches back to general.
- **Cross-server system feed:**
  - `Feed` messages from `G_<guildId>` are game-written lines with no player text: online/offline, join/leave/kick, rank changes, and "MOTD updated" (the MOTD text itself is read from the record in the panel).
  - They show in the Guild tab as system messages (`TextChannel:DisplaySystemMessage` on the client), tinted in the guild colour.
- **Deferred, and a question for the owner (Q8): relaying what members type across servers.**
  - Roblox's documented API has no custom cross-server channel, so we would have to filter on the sending server ourselves (`FilterStringAsync` plus the broadcast filter), check `CanUsersChatAsync` for each recipient, and rebuild reporting and muting.
  - That is real compliance work. "Join their server" covers the meeting use case first.

### 2.8 Greenhaven: guild quarter and meeting spot

GDD 2.2 asks for a guild quarter. Rhea's Zone is "Guild Hall".

| Piece | What | Owner |
|---|---|---|
| Guild Quarter | A courtyard next to the Adventurers' Guild hall, with benches, lamps and space for about 15 people. | H |
| `GuildRegistrar` | A desk or lectern part beside Rhea. GuildService adds the prompt. | H places, J scripts |
| `GuildBoard` | A wall board with a SurfaceGui listing the guilds that have members on this server: tag, name, colours and count. It is built on each client from replicated player attributes (`GuildId`, `GuildTag`, `GuildC1`, `GuildC2`), so it needs no remote. | H places, J scripts (client module) |
| `GuildBanner` × 6 | Banner stands: a pole plus cloth parts from Blender or simple parts, with no symbols. Each client colours them for the top 6 guilds present on the server (by member count, then name), and shows the tag on a small plate. Empty stands show a plain neutral cloth. | H places, J scripts |

- A private instanced guild hall (its own reserved server, like the dungeon) is deferred.
- The visuals (banner cloth shape, board look, the quarter's layout) are shown to the owner as sheets before any building (the standing rule).

### 2.9 Showing guilds on players

- Server-set **player attributes**: `GuildId`, `GuildTag`, `GuildC1`, `GuildC2`, and `GuildRank`. They replicate and are free for every client.
- **Overhead tag:** a small BillboardGui under the Roblox name shows `[TAG]` in the guild's first colour. Members of your own guild get a slightly brighter tag. Up to 60 studs, at most 20 shown, nearest first.
- **Guild member in the player menu:** "Iron Wolves · Officer".

### 2.10 Deferred (v2+)

| Feature | Why later |
|---|---|
| Guild bank | Shared items need a cross-server escrow. That is GDD 11.4's dupe risk, and it should come with the auction. |
| Guild levels, XP, perks | Needs a design for contribution sources and balance, and touches the economy. |
| Guild wars, GvG events | Needs PvP, which the game doesn't have. |
| Emblems | Needs a symbol set approved by the owner (no crosses or religious shapes). |
| Private guild hall | A new Place or reserved server, plus building work. |
| Cross-server chat relay | Compliance work (§2.7). |
| Leader auto-transfer after inactivity, rename (paid), guild search / recruitment board | Polish after real usage. |

---

## 3. Party polish (what I's party lacks for a social hub)

I's party works: invites, frames, the dungeon. These additions are small. They hook into `PartyService.Changed` and `GetParty`, which already exist, so **PartyService itself does not change**.

1. **Party chat**:
   - A `TextChannel` named `Party_<partyId>` per party, created and destroyed by J's `SocialChatService` on `PartyService.Changed`. Members are added and removed.
   - A **Party** tab and `/p`. Native filtering. It only exists on Greenhaven; the dungeon place already has just the party on the server, so general chat covers it there.
2. **Overhead marker**: party members get a small emerald diamond above the name, and the leader a gold one. Shapes are a diamond and a ring, never a cross.
3. **Edge-of-screen arrows**: when a party member is off screen and more than 40 studs away, an emerald arrow on the screen edge points to them, with their name and distance. At most 3. It is hidden while a menu is open.
4. **Player context menu (`PlayerMenu`)**, the shared entry point for every social action:
   - Opens by clicking or tapping another player's character within 40 studs. PC: left click with no target lock under the cursor. Touch: tap the character.
   - Also opens from any player row (Party, Guild roster, "Players here").
   - Contents: name, level, school and guild; **Invite to party**, **Trade**, **Invite to guild** (if allowed), **Add friend** (`StarterGui:SetCore("PromptSendFriendRequest", player)`), and **Inspect** (weapon name and tier, Mastery levels; read-only and server-built, see `Inspect` in §4.1).
   - Gamepad: the Party panel's existing "Players here" list (I's Invite tab) gets the same buttons.
5. **Social settings** (`Settings.Social`): toggles for Trade requests, Guild invites and Party invites, in the Guild panel's Settings tab, until a Settings menu exists. PartyService (I) should honour `PartyInvites`: a one-line check.

---

## 4. Integration

### 4.1 Net remotes (coordinator adds them to `Net/Definitions`)

The ids follow the existing patterns:
- `isTradeId`: `^trd_%x%x%x%x%x%x%x%x$`;
- `isGuildId`: `^gld_%x%x%x%x%x%x%x%x$`;
- the existing `isGuid`, `isId` and `isUserId`.

Rate is tokens per second. The token bucket's capacity equals Rate, so slow actions use Rate 1 plus a server-side cooldown.

```lua
-- Trade (TradeService, Greenhaven)
TradeRequest  = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
TradeRespond  = { Direction = "ToServer", Rate = 4, Validate = function(id, accept) return isTradeId(id) and type(accept) == "boolean" end },
TradeAddItem  = { Direction = "ToServer", Rate = 8, Validate = function(id, guid) return isTradeId(id) and isGuid(guid) end },
TradeAddStack = { Direction = "ToServer", Rate = 8, Validate = function(id, stackId, count) return isTradeId(id) and isId(stackId) and Validate.integer(count, 1, 100000) end },
TradeRemove   = { Direction = "ToServer", Rate = 8, Validate = function(id, slot) return isTradeId(id) and Validate.integer(slot, 1, 8) end },
TradeSetGold  = { Direction = "ToServer", Rate = 4, Validate = function(id, amount) return isTradeId(id) and Validate.integer(amount, 0, Balance.Trade.MaxGold) end },
TradeReady    = { Direction = "ToServer", Rate = 4, Validate = function(id, ready) return isTradeId(id) and type(ready) == "boolean" end },
TradeConfirm  = { Direction = "ToServer", Rate = 2, Validate = function(id, version) return isTradeId(id) and Validate.integer(version, 1, 2^31) end },
TradeCancel   = { Direction = "ToServer", Rate = 2, Validate = function(id) return isTradeId(id) end },

-- Guild (GuildService, Greenhaven; the dungeon place doesn't run it)
GuildCreate      = { Direction = "ToServer", Rate = 1, Validate = function(name, tag, c1, c2)
	return Validate.shortString(name, 20) and Validate.shortString(tag, 4)
		and Validate.integer(c1, 1, #Balance.Guild.Colors) and Validate.integer(c2, 1, #Balance.Guild.Colors) end },
GuildInvite      = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
GuildInviteName  = { Direction = "ToServer", Rate = 1, Validate = function(name) return Validate.shortString(name, 20) end }, -- cross-server, exact username
GuildRespond     = { Direction = "ToServer", Rate = 2, Validate = function(guildId, accept) return isGuildId(guildId) and type(accept) == "boolean" end },
GuildLeave       = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
GuildKick        = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
GuildSetRank     = { Direction = "ToServer", Rate = 1, Validate = function(userId, rank) return isUserId(userId) and Validate.oneOf(rank, { "Officer", "Member" }) end },
GuildTransfer    = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
GuildDisband     = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
GuildSetMotd     = { Direction = "ToServer", Rate = 1, Validate = function(text) return type(text) == "string" and #text <= 120 end },
GuildRoster      = { Direction = "ToServer", Rate = 1, Validate = function() return true end },   -- server: 10 s cache
GuildJoinServer  = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
-- Social
SetSocialSetting = { Direction = "ToServer", Rate = 2, Validate = function(key, on) return Validate.oneOf(key, { "Trades", "GuildInvites", "PartyInvites" }) and type(on) == "boolean" end },
Inspect          = { Direction = "ToServer", Rate = 2, Validate = function(userId) return isUserId(userId) end },

TradeState     = { Direction = "ToClient" }, -- (view: TradeView?) nil = closed
TradeRequested = { Direction = "ToClient" }, -- ({ TradeId, FromUserId, FromName, ExpiresIn })
GuildState     = { Direction = "ToClient" }, -- (view: GuildView?) nil = no guild
GuildInvited   = { Direction = "ToClient" }, -- ({ GuildId, Name, Tag, Colors, FromName, ExpiresIn })
GuildRosterList = { Direction = "ToClient" }, -- ({ RosterRow })
GuildFeed      = { Direction = "ToClient" }, -- ({ Text, At }) system feed line for the Guild chat tab
InspectResult  = { Direction = "ToClient" }, -- ({ UserId, Name, Level, School, Weapon, Tier, Mastery = { [school] = level }, Guild? })
```

**Payloads**

```lua
TradeView = { Id, Version, ConfirmAt = serverTime, State,
	Me = SideView, Them = SideView & { UserId, Name } }
SideView = { Gold, Ready, Confirmed,
	Slots = { { Kind = "Item", Guid?, Id, Quality, Enhance, Rarity } | { Kind = "Stack", Id, Count } },
	Changed = { [slot] = true }? }            -- slots changed since the previous view (for the flash)
GuildView = { Id, Name, Tag, Colors = { c1, c2 }, Rank, Motd, MemberCount, MaxMembers, LeaderId, Log = { ... } }
```

- **Notify kinds (toasts):**
  - `Trade { Event = "Requested"|"Declined"|"Cancelled"|"Completed", Text }`;
  - `Guild { Event = "Created"|"Joined"|"Left"|"Kicked"|"Rank"|"Disbanded"|"Invite", Text }`.
- Errors use `Notify("Message")`, as everywhere else.

### 4.2 Balance (coordinator)

```lua
Balance.Trade = {
	MinLevel = 5, StartRange = 15, CancelRange = 30, RequestTimeout = 20, RequestCooldown = 10,
	MaxSlots = 8, MaxGold = 1000000, ConfirmDelay = 3, IdleTimeout = 180, CompletedCooldown = 5,
	SettleTimeout = 15, LogKeep = 20, LogLargeValue = 10000, CheckInterval = 0.5,
}
Balance.Guild = {
	CreateLevel = 10, CreateCost = 2500, MaxMembers = 30, MaxOfficers = 5, MaxOpenInvites = 5,
	InviteTTL = 300, RejoinCooldown = 43200, MotdMax = 120, LogKeep = 30, DisbandMaxMembers = 1,
	NameMin = 3, NameMax = 20, TagMin = 2, TagMax = 4,
	PresenceTTL = 120, PresenceRefresh = 60, RecordRefresh = 300, RosterCache = 10,
	Colors = { -- 12 palette entries, Elegant Dark Fantasy (final values with C's Theme)
		Color3.fromRGB(196, 160, 82), Color3.fromRGB(46, 160, 110), Color3.fromRGB(150, 40, 48), ... },
}
Balance.Social = { MenuRange = 40, ArrowMinDistance = 40, MaxArrows = 3, TagRange = 60, MaxTags = 20 }
```

### 4.3 Profile v5 (A: PlayerDataService)

`MIGRATIONS[4]` adds only the missing or wrongly typed fields (the same style as v3 and v4):

```lua
Guild = { Id = "", JoinedAt = 0, LeftAt = 0 },         -- "" = no guild (nil can't sit in the template)
TradeLog = {},                                         -- newest Balance.Trade.LogKeep receipts
Settings = { Social = { Trades = true, GuildInvites = true, PartyInvites = true } },
```

A also adds to **InventoryService**:
- `TakeItem(player, guid) -> { Id, Quality, Enhance, EnhanceFails }?`: removes the item and returns a copy of its fields. It is nil if the item is missing, equipped or Bound. It is synchronous.
- `PutItem(player, fields) -> guid?`: inserts with a new guid. It is nil if the inventory is full (TradeService pre-checks capacity) or the Id is unknown. It never sets `Bound`. It is synchronous and replicates.
- These keep CONTRACTS' rule that only InventoryService touches items.
- `CreateItem` stays as it is.

### 4.4 Files and owners

| File | New / changed | Owner | What |
|---|---|---|---|
| `server/Services/TradeService.luau` | new | **J** | §1 entirely. API: `IsTrading(p)`, `IsSettling(p)`, `Busy(p)`. |
| `server/Services/GuildService.luau` | new | **J** | §2: records, name index, presence, MessagingService topics, invites, ranks, attributes, registrar prompt, `JoinServer` request (calls TravelService). |
| `server/Services/SocialChatService.luau` | new | **J** | Guild and party `TextChannel`s and membership. Reads PartyService and GuildService signals. |
| `client/Controllers/SocialController.luau` | new | **J** | Trade, guild and invite state; PlayerMenu targeting (click or tap on characters); chat tabs and `/g` `/p` commands. |
| `client/UI/TradePanel.luau`, `GuildPanel.luau`, `GuildCreate.luau`, `PlayerMenu.luau`, `SocialMarkers.luau` (party diamonds, arrows, guild tags), `GuildBoard.luau` (board and banners) | new | **J** | In Theme style C, through `Widgets`. Mounted through C's hooks (below). |
| `shared/Net/Definitions.luau`, `shared/Data/Balance.luau`, optional `Tradeable` flags in `Items`/`Weapons` | changed | coordinator | §4.1, §4.2 |
| `server/PlaceConfig.luau` | changed | coordinator | Hub adds `TradeService`, `GuildService`, `SocialChatService` at the end (OPTIONAL until they exist). The Dungeon place doesn't run them. |
| `client/ClientBootstrap.client.luau` | changed | coordinator | Loads `SocialController` (if it exists) after `PartyController`. |
| `docs/CONTRACTS.md` | changed | coordinator | A new "Slice 8: Social" section. |
| `PlayerDataService.luau`, `InventoryService.luau` | changed | **A** | v5 migration; `TakeItem` and `PutItem`. |
| `PartyService.luau` | changed | **I** | Honour `Settings.Social.PartyInvites` (a one-line refusal). |
| `TravelService.luau` | changed | **I** | Refuse `DungeonStart` while `TradeService:Busy(member)`. Add `:JoinServer(player, jobId) -> (ok, reason)`: SaveAsync, then teleport to a Greenhaven instance by `ServerInstanceId`, with the same retry rules as the dungeon return. |
| `PartyPanel.luau` | changed | **I** | The "Players here" rows get Trade and Guild-invite buttons, through `PlayerMenu` (J provides `PlayerMenu.actionsFor(userId)`). |
| `UIController`, `InputController`, `HUD`, `MobileControls`, `InteractionController` | changed | **C** | Below. |
| Map: Guild Quarter, `GuildRegistrar`, `GuildBoard`, 6 × `GuildBanner` | Studio | **H** (after the sheet is approved) | §2.8 |
| Banner cloth and pole mesh (optional) | Blender | coordinator/G | Free Blender props, no symbols. |

**C's wiring**
- **Menus:**
  - `Menus.Guild = GuildPanel.new(gui, registry)` (key **G**, a 6th menu button with a banner icon);
  - `Menus.Trade = TradePanel.new(...)`. It has no key or button: it opens on `TradeState`, and closing it sends `TradeCancel`.
- **Interactions:** `INTERACTION_MENUS.GuildRegistrar = "GuildCreate"`, plus the InteractionController kind `GuildRegistrar`.
- **Mount hooks**, the same pattern C gave I (optional, through `UI:FindFirstChild`):
  - `PlayerMenu.new(gui, registry)` as an overlay, not a menu (it doesn't close the open menu);
  - `SocialMarkers.new(fullCanvasSlot, registry, { Touch })`.
- **Input:** `G` = `ToggleGuild`. Gamepad: no dedicated binding in v1; it uses the menu button.
- **HUD menu with 6 buttons:**
  - PC column y 100..370 (wrap rules unchanged);
  - phone row x 8..326, with the chips moving to x 334. On phones under 667 wide, the row wraps to two rows of 3 (C decides).
- **Toasts** handle `Trade` and `Guild`.
- **Chat:** `TextChatService.ChannelTabsConfiguration.Enabled = true`. J's controller adds the tabs and commands, and C confirms nothing in the HUD collides with the taller chat box (bottom-right).

### 4.5 UI layouts (style C, 700 × 316 design canvas; mock-up sheets come before any code)

- **TradePanel** (700 × 316, three columns):
  - left 230: your tradeable inventory list, with untradeable rows greyed and their reason;
  - middle 220: **Your offer**, 8 slots in 2 rows of 4, plus a Gold field and stepper;
  - right 220: **<Name>'s offer**, 8 slots plus their Gold, with flashing "Changed" tags.
  - Bottom bar: `Ready` (toggle), `Confirm (3…2…1)`, `Cancel`, and status lines ("Waiting for Mira to get ready", "Both ready: check and confirm").
  - Before Confirm, a summary line: "You give: 2 items, 3 stacks, 1 200 Gold · You get: …".
- **GuildPanel** (tabs Roster / Guild / Invites / Settings):
  - **Roster:** sorted Online-here, Online elsewhere, Offline. Row: rank pip, name, level, school, status ("Here", "Other server", "Ruins", "Offline 3 d"), and actions by rank (Kick, Promote/Demote, Make leader, Join server).
  - **Guild:** name and tag in the guild colours, members n/30, MOTD (editable by Officers and the Leader), the log, Leave or Disband.
  - **Invites:** received invites (Accept/Decline). Officers also get an "Invite by username" field.
  - **Settings:** the three social toggles.
  - **No guild:** the invites list plus "Found a guild at the Guild Registry in the Guild Quarter (level 10, 2 500 Gold)."
- **GuildCreate** (opened at the registrar): name field, tag field, two colour pickers (12 swatches), a live preview of `[TAG]` and a banner swatch, the cost and requirements with reasons for disabled states, and Create.
- **PlayerMenu:** a 200-wide card next to the clicked character (centred on phones): name, `Lv 12 · Bow`, `[IRWF] Iron Wolves`, then buttons stacked 36 tall (48 on touch).
- **Invite popups** (trade and guild) reuse I's PartyFrames invite-row style ("Trade: Mira", "Guild: Iron Wolves").

---

## 5. Test plan (coordinator)

**Setup**
- Studio → Test → Clients and Servers → **Local Server, 2 players**.
- API access is already on, so DataStore and MemoryStore work in Studio (the `_studio` stores).
- MessagingService doesn't connect different Studio sessions, so the cross-server cases (G-X) need a **published** test with 2 accounts. The owner publishes.
- Dev hooks (server, Studio only, through `execute_luau` or the command bar):
  - `TradeService.DevDump(player)` (inventory, gold and receipts);
  - `GuildService.DevSetRecord(guildId, fn)` (simulate offline kicks);
  - `GuildService.DevPresence()`.
- Use `DevSetLevel` where existing hooks allow; otherwise set `Level` through the data hook.

### Trade (Studio, 2 clients)

| # | Steps | Expect |
|---|---|---|
| T1 | P1 and P2 at level ≥ 5 in town. P1 player menu → Trade, P2 accepts. | Both panels open. |
| T2 | P1 offers a Fine +2 sword, 5 iron ore and 300 Gold; P2 offers 2 potions. Both Ready, wait 3 s, both Confirm. | The swap is exact. The sword keeps Fine +2 with a new guid. `[Trade]` log line. `DevDump` shows the receipts in both profiles. The `SaveNow` print fires for both. |
| T3 | Both Ready, then P2 changes their Gold. | Both are un-readied, Confirm is locked 3 s, and P1 sees the "Changed" flash. |
| T4 | P1 sends a stale `TradeConfirm(id, oldVersion)` from the command bar. | Refused with "The offer changed". |
| T5 | Offer the Bound starter, the equipped Primary, `potion_xp`, `quest_heart_seed`. | All refused. The client greys them out, and a server Message comes for a forced remote. |
| T6 | Fill P2's inventory to 60, then P1 offers 1 item. | The commit is refused with "inventory is full". Nothing moves, and both stay in the window. |
| T7 | After Ready, P1 spends Gold at the shop with the panel open (or `DevSetGold`). | The commit re-check fails with "Gold changed", and nothing moves. |
| T8 | Walk 31 studs apart; leave the SafeZone; hit a training dummy; die. | Each one cancels the trade. |
| T9 | P2 closes their client mid-trade, before and after P1's Confirm. | Cancelled, and P1 keeps everything. |
| T10 | Level 4 player; a player outside town; a P2 with Trades off. | Each refused with its message. |
| T11 | Spam TradeRequest and TradeAddItem from the command bar. | Rate-limit warnings and no state corruption. |
| T12 | Right after a trade, P1 starts a dungeon at once. | Refused until settled (≤ 15 s). |
| T13 | After T2, stop Play and start it again (API access on). | Both inventories persisted as traded. |

### Guild (Studio, 2 clients)

| # | Steps | Expect |
|---|---|---|
| G1 | P1 (level 10, 2 500+ Gold) at the registrar creates "Iron Wolves" [IRWF]. | Gold −2500. `[IRWF]` over P1. GuildPanel shows Leader. `GuildNames_v1_studio` has both keys. |
| G2 | P2 tries the name "iron wolves", the tag "irwf", a reserved word, a filtered word, "ab", "A  B" and a 21-character name. | Each refused with the right message. P2's Gold is unchanged. |
| G3 | P1 invites P2 (player menu); P2 accepts. | Both in the roster ("Here"). A guild chat tab appears and messages pass between them. Banner stand 1 shows the guild's colours. |
| G4 | P1 promotes P2 to Officer; P2 tries to kick P1 and to promote. | Refused. |
| G5 | P2 (Officer) invites P3, if a third client is available; otherwise skip. | — |
| G6 | P1 tries to leave. | Refused: transfer first. Transfer to P2 → P1 becomes Officer. |
| G7 | P2 kicks P1. | P1 loses the tag, the channel and the attributes, gets a toast, and the 12 h cooldown starts (founding is refused). |
| G8 | Stop and restart Play. | The guild record and pointers persist. Roster ranks are correct. |
| G9 | With P2 offline (not in the session), `DevSetRecord` removes P2; then P2 joins. | P2's pointer is cleared with "You are no longer in Iron Wolves". |
| G10 | The last member disbands. | Names released. "Iron Wolves" can be founded again. |
| G11 | Edit the MOTD with a filtered word. | Stored filtered ("####"); shown to both. |

### Party polish (Studio, 2 clients)

| # | Steps | Expect |
|---|---|---|
| P1 | Form a party. | A party chat tab and `/p` work. Emerald diamond over the member, gold over the leader. |
| P2 | Walk 50+ studs away, out of view. | An edge arrow with name and distance shows, and hides while a menu is open. |
| P3 | Turn off Party invites in the settings, then get invited. | Refused with a message. |
| P4 | PlayerMenu → Add friend. | The Roblox friend prompt shows; in Studio this may no-op, so just check there's no error. |

### Cross-server (published, 2 accounts, 2 Greenhaven servers)

| # | Steps | Expect |
|---|---|---|
| X1 | Guild with A on server 1 and B on server 2. | Roster shows "Other server" within about 60 s, and feed lines "B came online" on A's side. |
| X2 | A invites C by username while C is on server 2. | C gets the invite popup and accepts; the roster updates on both. |
| X3 | A presses "Join server" on B's row. | A lands on B's server; the profile loads (teleport lock wait). |
| X4 | A (Leader) kicks B while B is on another server. | B is notified within seconds and loses the tag and channel. |
| X5 | Two servers write to the guild at the same moment (promote on 1, MOTD on 2). | Both changes are kept (UpdateAsync), and Rev +2. |

---

## 6. Open questions for the owner (with my recommendation)

**Approved by the owner 2026-12-15, all 18 answers as recommended** ("Да, утверждаем"). Next: step 18, the mock-up
sheets in `concepts/23-social/`, for the owner's approval before any code.

**Step 18 sheets (2026-12-15, approved by the owner):** `concepts/23-social/` has `trade-panel.png`, `guild-panel.png`,
`guild-create.png`, `player-menu.png` (with markers, tags, edge arrow, phone layout and Inspect) and
`guild-quarter.png` (plan for H, banner stand, Guild Board, registry desk). Sources are HTML/CSS in
`concepts/23-social/src/`, using the Theme.luau tokens. Re-render with headless Chrome:
`"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --window-size=1600,<h> --screenshot=../<name>.png file://<abs>/src/<name>.html`.
The close button is the same thin × that C's `Widgets.window` already draws. The 12-colour guild palette on the GuildCreate
sheet is a proposal for `Balance.Guild.Colors`.

1. **Guilds now, although the GDD has them "after release"?** **Recommend: yes, v1 as in §2.1.** It has no guild bank, levels, wars or emblems, and nothing that can duplicate items. The GDD gets a note.
2. **Trade only inside the town SafeZone?** **Recommend: yes.** It is the social hub, and it keeps trades away from combat.
3. **Gold tax on trades?** **Recommend: none in v1.** Gold moves are logged and large trades are flagged. A fee comes with the auction (GDD 11.4, 5 %).
4. **Daily caps on trades or Gold?** **Recommend: no.** Level 5 is the gate, with only a sanity cap of 1 000 000 Gold per trade.
5. **Slots per side?** **Recommend: 8 items or stacks, plus Gold.**
6. **Guild founding price and level?** **Recommend: 2 500 Gold at level 10.** About an Elemental weapon's Value: a real Gold sink, reachable mid-game.
7. **Member cap?** **Recommend: 30** (a full Greenhaven server), with a bigger cap later through guild levels.
8. **Cross-server guild chat?** **Recommend:** v1 has the guild channel on each server, plus a cross-server system feed and "Join their server". Relaying member text across servers comes later, because Roblox has no API for custom cross-server channels, so filtering, reporting and muting would be ours to build.
9. **Invites to players on other servers by username?** **Recommend: yes, online players only.** Offline invites are not stored.
10. **`[TAG]` above player heads?** **Recommend: yes.** It's small, in the guild colour, and shown for up to 20 nearest players.
11. **Rejoin cooldown after leaving or being kicked?** **Recommend: 12 h** (it stops guild-hopping); 24 h is also common.
12. **Guild hall?** **Recommend:** v1 is a Guild Quarter courtyard next to Rhea: a registry desk, a Guild Board, and 6 banner stands coloured by the guilds present. A private instanced hall comes later. H shows the layout sheet first.
13. **Disband only when alone?** **Recommend: yes for v1.** A Leader with members must transfer leadership first, so nobody's guild vanishes by surprise.
14. **Separate `_studio` DataStores for guilds and the trade audit in Studio tests?** **Recommend: yes.** Live guild names are never claimed by tests.
15. **Clicking another player's character opens the player menu** (Party / Trade / Guild / Add friend / Inspect)? **Recommend: yes.** It is the main social entry point.
16. **Party chat tab and party markers (diamonds, edge arrows)?** **Recommend: yes.** They are cheap and help meeting up in town.
17. **Guild colours: 2 of 12 palette colours, with no emblem shapes in v1?** **Recommend: yes.** An emblem set comes later as an owner-approved sheet, with no crosses.
18. **Next step after approval:**
    - J makes mock-up sheets for TradePanel, GuildPanel, GuildCreate and PlayerMenu, and a Guild Quarter sketch, for the owner.
    - Then the coordinator lands the shared data (§4.1–4.3) and A, C, I and H get their small parts.
    - Then J writes its files.
    - **Recommend:** trade first (it's in the GDD MVP), guilds second.

---

## 7. Implementation notes (step 19: code; owner-tested 2026-12-16, not committed)

**Status: owner-tested** on a 2-player Studio local server (2026-12-16) with the checklist in the coordinator's
notes (`J-2player-checklist.md`): trade (items, Gold, CHANGED reset, 3 s lock, walk-away cancel), founding, invite,
accept, `[TAG]` above heads, banner and board, kick / leave, player menu, party diamonds and arrows, `/g` `/p` `/s`.
All passed. The local server was laggy, but nothing broke. The code is in Greenhaven v49. Still untested, waiting for
a published test with two servers: invite by username across servers, Join their server, the cross-server guild
feed and presence (§5, Cross-server).

### 7.1 Trade (2026-12-15; owner-tested 2026-12-16)

Files (all J):
- `server/Services/TradeService.luau`: §1 as designed. Notes on the details the design left open:
  - **Ready** bumps `Version` but does not clear the other side's Ready or move `ConfirmAt`. Un-ready and every offer
    change call `touch` (Version +1, both un-readied, `ConfirmAt = now + ConfirmDelay`). Confirm doesn't bump Version.
  - Editing while Ready is refused ("Press Ready again to unlock your offer first."). Pressing Ready first re-checks
    both offers; if anything changed it un-readies both instead.
  - Every 0.5 s (and on every remote) the session conditions are checked, and offers are re-validated: a slot whose
    item changed or left (forge, equip), a stack that shrank, or Gold the owner spent is dropped or lowered, both sides
    are un-readied and the other side sees the CHANGED flash.
  - `SideView.Changed` is a **list** of slot numbers (a sparse `{ [slot] = true }` is unreliable over a remote), plus
    `GoldChanged = true` when that side's Gold changed.
  - Commit: take (TakeItem, Consume, SpendGold) from both, then give (PutItem, AddStack, AddGold), with an undo list
    rolled back in reverse on any false. Receipts `{ Id, With, At, Gave, Got }` (each `{ Items = { Id, Quality,
    Enhance, Guid, NewGuid }, Stacks, Gold }`) go to `TradeLog`, newest first, trimmed to `LogKeep`.
  - **Settling:** instead of `SaveNow`, both players' `SaveAsync` run in their own threads; settling ends when both
    return or after `SettleTimeout`. `CompletedCooldown` (5 s) applies on top.
  - Audit: `TradeAudit_v1` (`TradeAudit_v1_studio` in Studio), key = trade id, best effort; in Studio without API
    access it warns once and stops trying.
  - One `[Trade]` print per open, cancel and completion; `[Trade] LARGE` when either side's Value total (Gold + item
    and stack `Value`) is at least `LogLargeValue`.
  - Request rules: one open outgoing request; 10 s per-target cooldown; the target's `Settings.Social.Trades`; when a
    session opens, every other request to or from either player is dropped (requesters get a Declined toast).
- `server/Services/SocialChatService.luau`: `SetSocialSetting`, `Inspect` (Level, primary weapon Id/Enhance/
  Quality/Tier/School, Mastery levels, `Guild` from `GuildService:PublicInfo(player)` once it exists) and the party
  chat channels (one `TextChannel` named "Party" with a `PartyId` attribute per real party, under
  `TextChatService.SocialChannels`, synced on `PartyService.Changed` and every 5 s). Guild channels: `:SyncGuilds()`
  (follows the `GuildId` player attribute), used by GuildService.
- `client/Controllers/SocialController.luau`: trade view and requests, Inspect results, social settings, the trade
  intents; and click/tap targeting: a short click or tap (< 0.35 s, < 12 px) on another player's character within
  `Social.MenuRange`, with no menu open, fires `MenuRequested(userId, designPosition)`.
- `client/UI/PlayerMenu.luau`: the card (name, `Lv · School` from Inspect or the party view, `[TAG] Guild`), the
  actions from `PlayerMenu.actionsFor(userId)` (disabled ones show the reason), Inspect details in the card, and the
  incoming **trade request rows** (top centre, Accept / Decline, timer bar). A tap outside, a menu opening, or the
  target leaving or walking past MenuRange + 10 closes the card.
- `client/UI/TradePanel.luau`: as the sheet; slots are 50 px (the sheet's 48 + C's slot widget). Tapping one of your
  slots takes it back; tapping a stack row opens a count picker (stepper + Add/Set). Their slots: tap shows the item
  line in the status bar. A tap outside the window does nothing (the backdrop is set non-interactable and a sink
  frame swallows the tap); only the close button or Cancel ends the trade.

### 7.2 Guilds (2026-12-15; owner-tested 2026-12-16, cross-server parts pending)

- `server/Services/GuildService.luau`: §2 as designed, with these decisions:
  - **Open invites live in the guild record** (`Invites = { [userId] = { At, Until, FromId, FromName, Name } }`)
    instead of a MemoryStore HashMap. Accepting is one UpdateAsync that re-checks the invite, the room and the
    cap together; the open-invite count is exact across servers. The inviter's server delivers the popup: same server
    directly, another server through `S_<JobId>` after a `Presence` lookup (exact username).
  - `Presence` value: `{ J, M = "Hub", L, S, N, G = guildId or "", I = accepts guild invites }`; the inviter's server
    refuses early when the target is in a guild or has invites off. Players in a dungeon look offline (the dungeon
    place doesn't run GuildService).
  - Every record change is one `UpdateAsync` whose transform re-checks the rule on the fresh record; one write per
    guild at a time per server; 3 tries with a growing pause. A transform that has nothing to change returns
    `(nil, nil)` and is not an error.
  - **A failed read never removes anyone:** `fetchRecord` returns `(record?, known)`; on load the pointer is cleared
    only when the store answered and the record is missing, disbanded or doesn't list the player. Otherwise it
    retries 3 × 10 s, then leaves guild features off for that session.
  - Name and tag claims in `GuildNames_v1`: free, or pointing to a disbanded or missing guild. Releasing writes
    `"<id>:released"` (an UpdateAsync can't delete), which counts as free.
  - Reserved words: exact `admin, mod, dev, gm, staff, owner, system, official`; contained `roblox, moderator,
    administrator, developer, frontier, greenhaven`; tags `ADM, ADMN, MOD, MODS, DEV, DEVS, GM, STAF, RBLX, SYS`.
    The two colours must differ.
  - Founding is allowed only within `Interact.Distance + 6` studs of a `GuildRegistrar` desk (in Studio, a map
    without one allows it anywhere).
  - `Seen` (os.time) is written to the member entry on logout, for "Offline 3 d" in the roster. Display names are
    refreshed on login when they differ.
  - **Studio:** DataStores are `Guilds_v1_studio` / `GuildNames_v1_studio` with API access, otherwise in memory for
    the session (warned once). MemoryStore and MessagingService are always in memory in Studio, which a 1-server
    local test needs. The text filter falls back to the typed text in Studio if it errors (warned).
  - GuildView adds `LeaderName`, `CreatedAt`, `OpenInvites` and `Invites` (`{ UserId, Name, FromName, Until }`) to
    §4.1. `GuildService:PublicInfo(player)` feeds Inspect.
- `client/Controllers/SocialController.luau`: guild state, received invites, roster, feed, the guild intents; chat
  commands `/g`, `/p`, `/s` (TextChatCommands that switch `ChatInputBarConfiguration.TargetTextChannel`); feed lines
  as system messages in the Guild tab, in the guild's first colour.
- `client/UI/GuildPanel.luau`, `GuildCreate.luau`: as the sheets. Kick, Make leader, Leave and Disband ask for
  confirmation. Without a guild only Invites and Settings show.
- `client/UI/PlayerMenu.luau`: guild invites join the trade request rows ("Guild: Iron Wolves [IRWF]").

### 7.3 Party polish and markers (owner-tested 2026-12-16)

- Party chat: SocialChatService (§7.1). PartyService itself is unchanged; I's `PartyInvites` check is already in.
- `client/UI/SocialMarkers.luau`: overhead `[TAG]` (guild colour, own guild brighter) and the party diamond (emerald,
  gold for the leader), up to `MaxTags` within `TagRange`; edge chevrons for up to `MaxArrows` party members off
  screen and farther than `ArrowMinDistance`, hidden while a menu is open. It also starts `GuildBoard`.
- `client/UI/GuildBoard.luau`: the `GuildBoard` SurfaceGui (tags, colours, members here; optional `BoardFace`
  attribute) and the six `GuildBanner` stands (tag and `Slot` on the Model; `Cloth` is recoloured, `[TAG]` goes on
  the brass `Plate`): top 6 guilds here; an empty stand keeps H's ivory cloth. Matches H's build (Greenhaven v47).
- Registrar prompt: F (gamepad Y), hold 0.4 s, reach 6 studs, no line of sight, so it doesn't fight Rhea's E "Talk"
  prompt 5.6 studs away.

### 7.4 Not done / for others

- I: PartyPanel's "Players here" rows can call `PlayerMenu.actionsFor(userId)` (each action has `Text`, `Enabled`,
  `Reason`, `Run`) or `SocialController:OpenPlayerMenu(userId)`.
- H: the Guild Quarter parts (`GuildRegistrar`, `GuildBoard`, 6 × `GuildBanner` with `Slot` and a `Cloth` part).
- Cross-server parts (presence, invites by username, Join their server, feed across servers) can only be checked
  in a published game with two servers (§5, Cross-server).

### 7.5 Zones behind portals (2026-12-16; I-zones-spec.md §1, §6; static checks only, not committed)

- **Where things run.** GuildService and SocialChatService run in the hub and in zones (PlaceConfig, §9.2).
  TradeService stays hub only. None of them run in the dungeon, so a player there looks offline to their guild.
- **Founding is hub only.** In a zone the `GuildRegistrar` prompt isn't created, and `GuildCreate` is refused with
  "Found a guild at the Guild Registry in Greenhaven." Zones have no Guild Board or banners; GuildBoard does nothing
  without its tags.
- **Presence** (both MemoryStore maps) adds `P` = the Places key (`Places.CurrentKey()`), and `M` is the real mode
  ("Hub" | "Zone"). An entry without `P` (written before Slice 9) counts as "Greenhaven".
- **Invite by username** reaches players in the hub or a zone (the `S_<JobId>` topic works on any server). A player
  in a dungeon is refused, as before.
- **Roster rows** add `PlaceKey`. GuildPanel sorts: here, then the same Place on another server, then other Places,
  then offline. The status reads "Other server" for the same Place and the Place's name for another one ("Iron
  Hills"). The button reads "Join their server" or "Join in Iron Hills".
- **Join their server** calls `TravelService:JoinPlaceServer(player, placeKey, jobId, { Kind = "Join" })` from the
  handler thread and shows `reason` on false. Until Slice 9 lands (no `JoinPlaceServer`) it falls back to
  `JoinServer(player, jobId)` for Greenhaven targets only.
- **Player menu:** party and guild invites work in the hub and in zones. Trade shows disabled in a zone
  ("Greenhaven only").
- Both sides read `Places.CurrentKey` and `Places.Get` only if they exist, so this code runs before and after the
  coordinator's §9.1 patch.
