# LeaseGov

LeaseGov is a Clarity smart contract deployed on the Stacks blockchain that coordinates collaborative governance for tenant communities. It provides a structured, on-chain framework for shared-space rule management, building amenity scheduling, community fund administration, and dispute resolution—all driven by tenant voting.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Error Reference](#error-reference)
- [Contract Functions](#contract-functions)
  - [Admin Functions](#admin-functions)
  - [Tenant Registration](#tenant-registration)
  - [Vote Delegation](#vote-delegation)
  - [Proposals](#proposals)
  - [Community Rules](#community-rules)
  - [Amenities](#amenities)
  - [Bookings](#bookings)
  - [Disputes](#disputes)
  - [Community Fund](#community-fund)
  - [Read-Only Functions](#read-only-functions)
- [Governance Parameters](#governance-parameters)
- [Proposal Lifecycle](#proposal-lifecycle)
- [Booking System](#booking-system)
- [Installation](#installation)
- [Running Tests](#running-tests)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)

---

## Overview

LeaseGov replaces informal or paper-based building governance with an auditable, tamper-resistant on-chain system. The contract owner (typically a building manager or co-op board) registers tenants. Registered tenants then create proposals, cast votes, enact rules, book shared amenities, contribute to a community fund, and file or resolve disputes—all without relying on a centralized intermediary beyond the initial registration step.

---

## Features

- **Tenant Registry** — Owner-managed registration with unit numbers, display names, reputation scores, and activity tracking.
- **Governance Proposals** — Four proposal types: community rules, amenity policies, budget items, and general resolutions.
- **Configurable Voting** — Adjustable voting period, quorum percentage, and approval threshold.
- **Vote Delegation** — Tenants may delegate their voting presence to another active tenant.
- **Community Rules** — Proposals that pass can be enacted as permanent, on-chain rule records.
- **Amenity Management** — Shared spaces and facilities with optional booking requirements and per-hour fees.
- **Booking System** — Hour-slot-based reservation system with conflict detection, fee collection, and automated refunds on cancellation.
- **Dispute Resolution** — Structured grievance filing, mediator assignment, and resolution with optional reputation penalties.
- **Community Fund** — STX accumulation from booking fees and voluntary contributions, disbursed via approved budget proposals.
- **Reputation Scoring** — Each tenant carries a 0–100 reputation score that decreases when dispute penalties are applied.

---

## Architecture

```
CONTRACT-OWNER
     |
     +-- register-tenant / deactivate-tenant / reactivate-tenant
     +-- set-governance-params / set-community-name
     +-- set-amenity-active / deactivate-rule
     +-- assign-mediator / resolve-dispute
     +-- release-funds

TENANT
     |
     +-- update-display-name
     +-- delegate-vote / revoke-delegation
     +-- create-proposal / cast-vote / finalize-proposal
     +-- enact-rule
     +-- add-amenity (requires passed PROPOSAL-TYPE-AMENITY)
     +-- book-amenity / cancel-booking
     +-- file-dispute / resolve-dispute (if assigned mediator)
     +-- contribute-to-fund

ANY ADDRESS
     +-- contribute-to-fund
     +-- all read-only functions
```

Data is stored across seven primary maps: `tenants`, `proposals`, `votes`, `rules`, `amenities`, `bookings`, and `disputes`, plus auxiliary maps for slot locks (`booking-slots`), tenant indexing (`tenant-by-index`), and delegation (`delegates`).

---

## Error Reference

| Constant | Code | Meaning |
|---|---|---|
| ERR-NOT-AUTHORIZED | u100 | Caller is not the contract owner |
| ERR-NOT-TENANT | u101 | Caller is not a registered active tenant |
| ERR-ALREADY-TENANT | u102 | Address is already registered |
| ERR-PROPOSAL-NOT-FOUND | u103 | No proposal exists with the given ID |
| ERR-PROPOSAL-EXPIRED | u104 | Voting window has already closed |
| ERR-PROPOSAL-ACTIVE | u105 | Proposal is still active (cannot finalize or re-activate) |
| ERR-ALREADY-VOTED | u106 | Caller has already cast a vote on this proposal |
| ERR-VOTE-PERIOD-OPEN | u107 | Voting window has not yet closed |
| ERR-QUORUM-NOT-MET | u108 | Insufficient participation to pass |
| ERR-ALREADY-EXECUTED | u109 | Proposal has already been executed |
| ERR-INVALID-PARAM | u110 | A parameter failed validation |
| ERR-RULE-NOT-FOUND | u111 | No rule exists with the given ID |
| ERR-AMENITY-NOT-FOUND | u112 | No amenity exists with the given ID |
| ERR-BOOKING-NOT-FOUND | u113 | No booking exists with the given ID |
| ERR-BOOKING-CONFLICT | u114 | Requested time slot is already reserved |
| ERR-NOT-BOOKING-OWNER | u115 | Caller did not create this booking |
| ERR-PROPOSAL-REJECTED | u117 | Proposal did not pass or was rejected |
| ERR-DISPUTE-NOT-FOUND | u118 | No dispute exists with the given ID |
| ERR-DISPUTE-RESOLVED | u119 | Dispute is already resolved |
| ERR-AMENITY-INACTIVE | u120 | Amenity is currently inactive |

---

## Contract Functions

### Admin Functions

#### `set-community-name`

```
(set-community-name (name (string-ascii 64)))
```

Updates the community display name stored in contract state. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| name | string-ascii 64 | New community name; must be non-empty |

Returns `(ok true)` on success.

---

#### `set-governance-params`

```
(set-governance-params
  (new-voting-period uint)
  (new-quorum-pct    uint)
  (new-approval-pct  uint))
```

Adjusts the three core governance parameters. Only the contract owner may call this function.

| Parameter | Type | Constraints | Description |
|---|---|---|---|
| new-voting-period | uint | 1 – 14400 blocks | Duration of the voting window |
| new-quorum-pct | uint | 1 – 100 | Percentage of registered tenants required to vote |
| new-approval-pct | uint | 1 – 100 | Percentage of decisive votes (yes + no) required for passage |

Returns `(ok true)` on success.

---

#### `deactivate-tenant`

```
(deactivate-tenant (addr principal))
```

Marks a tenant as inactive. Inactive tenants cannot create proposals, vote, book amenities, or file disputes. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| addr | principal | Address of the tenant to deactivate |

Returns `(ok true)` on success.

---

#### `reactivate-tenant`

```
(reactivate-tenant (addr principal))
```

Restores a previously deactivated tenant to active status. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| addr | principal | Address of the tenant to reactivate |

Returns `(ok true)` on success.

---

### Tenant Registration

#### `register-tenant`

```
(register-tenant
  (addr         principal)
  (unit-number  (string-ascii 16))
  (display-name (string-ascii 64)))
```

Registers a new tenant in the registry. The tenant is assigned an initial reputation score of 75 and indexed for quorum calculations. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| addr | principal | Wallet address of the incoming tenant |
| unit-number | string-ascii 16 | Apartment or unit identifier |
| display-name | string-ascii 64 | Human-readable name for the tenant |

Returns `(ok <tenant-index>)` where the index is the zero-based position of the new tenant in the registry.

---

#### `update-display-name`

```
(update-display-name (display-name (string-ascii 64)))
```

Allows a registered active tenant to update their own display name.

| Parameter | Type | Description |
|---|---|---|
| display-name | string-ascii 64 | New display name; must be non-empty |

Returns `(ok true)` on success.

---

### Vote Delegation

#### `delegate-vote`

```
(delegate-vote (to principal))
```

Records a delegation from the calling tenant to another active tenant. Delegation is stored on-chain and can be queried by off-chain voting aggregators. Note: the current contract uses delegation as a signal; vote tallying using delegation must be implemented off-chain or in a future contract upgrade.

| Parameter | Type | Description |
|---|---|---|
| to | principal | Address of the tenant receiving the delegation; must be active and different from the caller |

Returns `(ok true)` on success.

---

#### `revoke-delegation`

```
(revoke-delegation)
```

Removes the calling tenant's current vote delegation. Takes no parameters.

Returns `(ok true)` on success.

---

### Proposals

#### `create-proposal`

```
(create-proposal
  (proposal-type uint)
  (title         (string-ascii 64))
  (description   (string-ascii 256))
  (payload-ref   (string-ascii 128)))
```

Creates a new governance proposal. The voting window opens immediately and closes at `current-block + voting-period`. Only registered active tenants may create proposals.

| Parameter | Type | Description |
|---|---|---|
| proposal-type | uint | `1` = Rule, `2` = Amenity, `3` = Budget, `4` = General |
| title | string-ascii 64 | Short title of the proposal; must be non-empty |
| description | string-ascii 256 | Summary of the proposal; must be non-empty |
| payload-ref | string-ascii 128 | IPFS CID or URL pointing to the full proposal document |

Returns `(ok <proposal-id>)` on success. The caller's `proposals-made` counter is incremented.

---

#### `cast-vote`

```
(cast-vote (proposal-id uint) (choice uint))
```

Casts a vote on an active proposal. Each tenant may vote once per proposal.

| Parameter | Type | Description |
|---|---|---|
| proposal-id | uint | ID of the target proposal |
| choice | uint | `1` = Yes, `2` = No, `3` = Abstain |

Returns `(ok true)` on success. The caller's `votes-cast` counter is incremented.

---

#### `finalize-proposal`

```
(finalize-proposal (proposal-id uint))
```

Closes voting and determines the outcome of a proposal. May be called by any address after the voting window has elapsed.

| Parameter | Type | Description |
|---|---|---|
| proposal-id | uint | ID of the proposal to finalize |

**Outcome logic:**

1. If total votes (yes + no + abstain) is less than the quorum threshold, status is set to `STATUS-REJECTED`.
2. If quorum is met but all votes are abstentions, status is set to `STATUS-REJECTED`.
3. If `(yes-votes * 100) >= (decisive-votes * approval-pct)`, status is set to `STATUS-PASSED`.
4. Otherwise, status is set to `STATUS-REJECTED`.

Returns `(ok <new-status>)` where new-status is `2` (PASSED) or `3` (REJECTED).

---

### Community Rules

#### `enact-rule`

```
(enact-rule
  (proposal-id uint)
  (title        (string-ascii 64))
  (description  (string-ascii 256))
  (category     (string-ascii 32)))
```

Converts a passed rule proposal into a permanent on-chain rule record. The referenced proposal is marked as `STATUS-EXECUTED`. Only registered active tenants may call this function, and the proposal must be of type `PROPOSAL-TYPE-RULE`, have status `STATUS-PASSED`, and not yet be executed.

| Parameter | Type | Description |
|---|---|---|
| proposal-id | uint | ID of the passed rule proposal |
| title | string-ascii 64 | Title for the rule record |
| description | string-ascii 256 | Full text of the rule |
| category | string-ascii 32 | Classification label (e.g., "noise", "parking", "pets") |

Returns `(ok <rule-id>)` on success.

---

#### `deactivate-rule`

```
(deactivate-rule (rule-id uint))
```

Marks an existing rule as inactive without deleting its record. Useful when a rule is superseded by a newer proposal. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| rule-id | uint | ID of the rule to deactivate |

Returns `(ok true)` on success.

---

### Amenities

#### `add-amenity`

```
(add-amenity
  (proposal-id      uint)
  (name             (string-ascii 64))
  (description      (string-ascii 256))
  (location         (string-ascii 64))
  (requires-booking bool)
  (max-capacity     uint)
  (booking-fee      uint))
```

Registers a shared amenity. The contract owner may bootstrap amenities by passing `proposal-id = 0`. Non-owner tenants must supply the ID of a passed, unexecuted `PROPOSAL-TYPE-AMENITY` proposal, which is then marked executed upon success.

| Parameter | Type | Description |
|---|---|---|
| proposal-id | uint | Governing proposal ID; use `0` for owner-bootstrapped amenities |
| name | string-ascii 64 | Amenity name (e.g., "Rooftop Terrace") |
| description | string-ascii 256 | Description of the amenity |
| location | string-ascii 64 | Physical location in the building |
| requires-booking | bool | Whether the amenity requires a reservation |
| max-capacity | uint | Maximum concurrent occupants; must be greater than 0 |
| booking-fee | uint | Fee in micro-STX per hour-slot; use `0` for free amenities |

Returns `(ok <amenity-id>)` on success.

---

#### `set-amenity-active`

```
(set-amenity-active (amenity-id uint) (active bool))
```

Toggles an amenity between active and inactive states. Inactive amenities cannot be booked. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| amenity-id | uint | ID of the amenity |
| active | bool | `true` to activate, `false` to deactivate |

Returns `(ok true)` on success.

---

### Bookings

Booking time is measured in hour-slots. The contract approximates one hour-slot as six Stacks blocks (assuming ~10-minute block times). The formula is:

```
current-hour-slot = stacks-block-height / 6
```

#### `book-amenity`

```
(book-amenity
  (amenity-id uint)
  (start-slot uint)
  (end-slot   uint)
  (purpose    (string-ascii 128)))
```

Reserves an amenity for a contiguous range of hour-slots. The contract performs a spot-check on the first and last slots for conflicts. If a booking fee applies, STX is transferred from the caller to the contract and added to the community fund. Only registered active tenants may book.

| Parameter | Type | Description |
|---|---|---|
| amenity-id | uint | ID of the amenity to book |
| start-slot | uint | First hour-slot of the reservation; must be in the future |
| end-slot | uint | Exclusive end hour-slot; must be greater than start-slot |
| purpose | string-ascii 128 | Description of intended use |

Constraints:
- `end-slot - start-slot` must not exceed `48` (MAX-BOOKING-DURATION).
- `start-slot` must be greater than `stacks-block-height / 6`.
- The amenity must be active and have `requires-booking` set to `true`.
- The start-slot and the slot immediately before end-slot must be unoccupied.

Returns `(ok <booking-id>)` on success.

---

#### `cancel-booking`

```
(cancel-booking (booking-id uint))
```

Cancels an existing booking. The booking owner or the contract owner may cancel. If the booking has not yet started and a fee was paid, the full fee is refunded from the community fund to the original booker.

| Parameter | Type | Description |
|---|---|---|
| booking-id | uint | ID of the booking to cancel |

Returns `(ok true)` on success.

---

### Disputes

#### `file-dispute`

```
(file-dispute
  (respondent   principal)
  (rule-id      uint)
  (description  (string-ascii 256))
  (evidence-ref (string-ascii 128)))
```

Files a formal dispute against another tenant. Both complainant and respondent must be registered active tenants. The dispute is created in `DISPUTE-OPEN` status with the contract owner set as the default mediator.

| Parameter | Type | Description |
|---|---|---|
| respondent | principal | Address of the tenant being complained about |
| rule-id | uint | ID of the rule allegedly violated; use `0` for general grievances |
| description | string-ascii 256 | Detailed account of the grievance |
| evidence-ref | string-ascii 128 | IPFS CID or URL pointing to supporting evidence |

Returns `(ok <dispute-id>)` on success.

---

#### `assign-mediator`

```
(assign-mediator (dispute-id uint) (mediator principal))
```

Designates an active tenant as the neutral mediator for an open dispute and advances the dispute to `DISPUTE-REVIEWED` status. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| dispute-id | uint | ID of the open dispute |
| mediator | principal | Address of the tenant to assign as mediator |

Returns `(ok true)` on success.

---

#### `resolve-dispute`

```
(resolve-dispute
  (dispute-id          uint)
  (resolution          (string-ascii 256))
  (penalize-respondent bool))
```

Closes a dispute with a written resolution. The contract owner or the assigned mediator may resolve. If `penalize-respondent` is `true`, the respondent's reputation score is reduced by 10 points (floored at 0).

| Parameter | Type | Description |
|---|---|---|
| dispute-id | uint | ID of the dispute to resolve |
| resolution | string-ascii 256 | Written outcome and rationale; must be non-empty |
| penalize-respondent | bool | Whether to apply a 10-point reputation penalty to the respondent |

Returns `(ok true)` on success.

---

### Community Fund

#### `contribute-to-fund`

```
(contribute-to-fund (amount uint))
```

Transfers STX from the caller to the contract and increases the tracked community fund balance. Any address may call this function.

| Parameter | Type | Description |
|---|---|---|
| amount | uint | Amount in micro-STX to contribute; must be greater than 0 |

Returns `(ok <new-fund-balance>)` on success.

---

#### `release-funds`

```
(release-funds
  (proposal-id uint)
  (payee       principal)
  (amount      uint))
```

Disburses STX from the community fund to a designated payee, backed by a passed and unexecuted `PROPOSAL-TYPE-BUDGET` proposal. The proposal is marked executed upon disbursement. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| proposal-id | uint | ID of the passed budget proposal authorizing the payment |
| payee | principal | Address to receive the funds |
| amount | uint | Amount in micro-STX to release; must not exceed the current fund balance |

Returns `(ok true)` on success.

---

### Read-Only Functions

All read-only functions are free to call and do not require authentication.

#### `get-community-info`

Returns a tuple with the current community state:

```
{
  name, tenant-count, proposal-count, rule-count,
  amenity-count, booking-count, dispute-count,
  community-fund, voting-period, quorum-pct,
  approval-pct, current-block
}
```

---

#### `get-tenant`

```
(get-tenant (addr principal))
```

Returns an `(optional {...})` with full tenant data for the given address, or `none` if not registered.

---

#### `get-tenant-by-index`

```
(get-tenant-by-index (index uint))
```

Returns an `(optional { tenant: principal })` for the given sequential tenant index.

---

#### `get-proposal`

```
(get-proposal (proposal-id uint))
```

Returns an `(optional {...})` with full proposal data.

---

#### `get-vote`

```
(get-vote (proposal-id uint) (voter principal))
```

Returns an `(optional { choice: uint, cast-at: uint })` for the given proposal and voter.

---

#### `get-rule`

```
(get-rule (rule-id uint))
```

Returns an `(optional {...})` with full rule data.

---

#### `get-amenity`

```
(get-amenity (amenity-id uint))
```

Returns an `(optional {...})` with full amenity data.

---

#### `get-booking`

```
(get-booking (booking-id uint))
```

Returns an `(optional {...})` with full booking data.

---

#### `get-dispute`

```
(get-dispute (dispute-id uint))
```

Returns an `(optional {...})` with full dispute data.

---

#### `get-delegate`

```
(get-delegate (tenant principal))
```

Returns an `(optional { delegate: principal })` if the tenant has an active delegation, or `none`.

---

#### `is-slot-available`

```
(is-slot-available (amenity-id uint) (hour-slot uint))
```

Returns `true` if the given hour-slot is unoccupied for the given amenity, `false` otherwise.

---

#### `check-quorum`

```
(check-quorum (proposal-id uint))
```

Returns a detailed vote summary tuple:

```
{
  yes-votes, no-votes, abstain-votes, total-votes,
  quorum-needed, quorum-met, approval-met,
  voting-ends-at, blocks-remaining
}
```

Returns `ERR-PROPOSAL-NOT-FOUND` if the proposal does not exist.

---

#### `get-tenant-reputation`

```
(get-tenant-reputation (addr principal))
```

Returns `(ok <reputation-score>)` for a registered tenant, or `ERR-NOT-TENANT`.

---

#### `get-current-block`

Returns the current `stacks-block-height` as a uint.

---

## Governance Parameters

| Parameter | Default | Minimum | Maximum | Description |
|---|---|---|---|---|
| voting-period | 1440 blocks | 1 | 14400 | ~10 days at 144 blocks/day |
| quorum-pct | 50 | 1 | 100 | Percentage of tenants that must vote |
| approval-pct | 60 | 1 | 100 | Percentage of yes+no votes that must be yes |

---

## Proposal Lifecycle

```
create-proposal  -->  STATUS-ACTIVE (voting window open)
                          |
                    [voting-ends-at reached]
                          |
                    finalize-proposal
                         / \
               REJECTED     PASSED
                              |
                    enact-rule / add-amenity / release-funds
                              |
                         STATUS-EXECUTED
```

A proposal moves from `ACTIVE` to either `PASSED` or `REJECTED` when `finalize-proposal` is called after the voting window closes. Passed proposals of type Rule, Amenity, or Budget must each be explicitly executed by a separate function call, at which point the proposal status advances to `EXECUTED`.

---

## Booking System

Hour-slots are calculated as:

```
hour-slot = block-height / 6
```

This assumes approximately 10-minute block times on the Stacks network, yielding roughly one hour-slot per six blocks.

**Conflict detection** is a boundary spot-check: the contract verifies that both `start-slot` and `end-slot - 1` are unoccupied. Full contiguous slot verification for all intermediate slots must be handled off-chain or by the client before submitting a booking transaction.

**Maximum booking duration** is 48 hour-slots (~48 hours).

**Refunds** are issued in full only when a booking is cancelled before its `start-slot` has been reached. Cancellations after the booking period begins are not refunded.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for integration tests)
- [Git](https://git-scm.com/)

### Install Clarinet

**macOS (Homebrew):**

```bash
brew install clarinet
```

**Linux / Windows (via pre-built binary):**

Download the latest release from the [Clarinet GitHub releases page](https://github.com/hirosystems/clarinet/releases) and add the binary to your `PATH`.

**Verify installation:**

```bash
clarinet --version
```

### Clone the Repository

```bash
git clone https://github.com/your-org/leasegov.git
cd leasegov
```

### Project Structure

```
leasegov/
├── contracts/
│   └── leasegov.clar
├── tests/
│   └── leasegov.test.ts
├── Clarinet.toml
└── README.md
```

### Initialize Clarinet Project (if starting from scratch)

```bash
clarinet new leasegov
cd leasegov
clarinet contract new leasegov
```

Copy the contract source into `contracts/leasegov.clar`.

---

## Running Tests

### Check Contract Syntax

```bash
clarinet check
```

### Launch the Clarinet Console (REPL)

```bash
clarinet console
```

Inside the console you can call functions directly:

```clarity
(contract-call? .leasegov get-community-info)

(contract-call? .leasegov register-tenant
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "4B"
  "Alice")

(contract-call? .leasegov create-proposal
  u1
  "No-Smoking Rule"
  "Prohibit smoking in all common areas and within 10 metres of building entrances."
  "ipfs://QmExampleCID")
```

### Run Automated Tests

```bash
clarinet test
```

To run a specific test file:

```bash
clarinet test tests/leasegov.test.ts
```

---

## Deployment

### Deploy to Testnet

1. **Configure your account.**

   Add your deployer private key to `~/.stacks-cli/config.json` or set the `STACKS_PRIVATE_KEY` environment variable. Ensure the account is funded with testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. **Update `Clarinet.toml`.**

   Confirm the contract entry matches your file name:

   ```toml
   [contracts.leasegov]
   path = "contracts/leasegov.clar"
   ```

3. **Deploy using Clarinet.**

   ```bash
   clarinet deployments apply --testnet
   ```

   Clarinet will generate and broadcast the deployment transaction. Note the contract address printed on completion.

4. **Verify on the Stacks Explorer.**

   Navigate to `https://explorer.hiro.so/txid/<TX_ID>?chain=testnet` to confirm the contract was deployed successfully.

### Deploy to Mainnet

1. **Fund your deployer address** with sufficient STX to cover the deployment fee.

2. **Review all governance parameters** in the contract constants and confirm they match your community's requirements before deploying. Parameters like `DEFAULT-VOTING-PERIOD`, `DEFAULT-QUORUM-PCT`, and `DEFAULT-APPROVAL-PCT` are set at deploy time as defaults; they can be updated post-deployment via `set-governance-params`, but initial values are not adjustable without redeployment.

3. **Deploy:**

   ```bash
   clarinet deployments apply --mainnet
   ```

4. **Post-deployment setup:**

   Call `set-community-name` to set your building's name, then begin registering tenants with `register-tenant`. Consider adding bootstrap amenities as the owner before delegating amenity management to tenant proposals.

### Post-Deployment Checklist

- [ ] `set-community-name` called with building name
- [ ] `set-governance-params` called if defaults need adjustment
- [ ] All initial tenants registered via `register-tenant`
- [ ] Bootstrap amenities added via `add-amenity` (owner, proposal-id = 0)
- [ ] Contract address communicated to all tenants
- [ ] Off-chain frontend or indexer pointed to contract address

---

## Security Considerations

- **Slot conflict detection is a boundary check only.** The contract checks `start-slot` and `end-slot - 1` for conflicts. It does not iterate over all intermediate slots. A tenant could theoretically overlap an intermediate slot if they craft start/end values that bracket an existing booking. Production deployments should validate full slot ranges off-chain before submitting booking transactions.

- **Vote delegation is advisory.** The on-chain delegation map records intent but does not automatically redirect votes. Vote tallying that incorporates delegations must be implemented at the application layer.

- **Contract owner holds significant power.** The owner can register and deactivate tenants, adjust governance parameters, deactivate rules and amenities, assign mediators, and release funds. Deployments should consider a multi-sig principal for `CONTRACT-OWNER`.

- **STX held in contract.** Booking fees and contributions accumulate in the contract's STX balance. Funds can only be released via `release-funds` backed by a passed budget proposal, or refunded on booking cancellation. There is no emergency withdrawal function.

- **Reputation cannot be increased on-chain.** The current implementation only decreases reputation via dispute penalties. Reputation increase logic should be added if reputation-gating of proposal creation or voting weight is desired in a future version.

- **No upgrade mechanism.** Clarity contracts are immutable once deployed. Plan governance parameters and data structures carefully before mainnet deployment. Major changes require redeployment and a data migration strategy.