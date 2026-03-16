;; LeaseGov - Collaborative governance for tenant communities
;; Coordinates decision-making for shared-space rules and building amenity policies

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-NOT-TENANT             (err u101))
(define-constant ERR-ALREADY-TENANT         (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND     (err u103))
(define-constant ERR-PROPOSAL-EXPIRED       (err u104))
(define-constant ERR-PROPOSAL-ACTIVE        (err u105))
(define-constant ERR-ALREADY-VOTED          (err u106))
(define-constant ERR-VOTE-PERIOD-OPEN       (err u107))
(define-constant ERR-QUORUM-NOT-MET         (err u108))
(define-constant ERR-ALREADY-EXECUTED       (err u109))
(define-constant ERR-INVALID-PARAM          (err u110))
(define-constant ERR-RULE-NOT-FOUND         (err u111))
(define-constant ERR-AMENITY-NOT-FOUND      (err u112))
(define-constant ERR-BOOKING-NOT-FOUND      (err u113))
(define-constant ERR-BOOKING-CONFLICT       (err u114))
(define-constant ERR-NOT-BOOKING-OWNER      (err u115))
(define-constant ERR-PROPOSAL-REJECTED      (err u117))
(define-constant ERR-DISPUTE-NOT-FOUND      (err u118))
(define-constant ERR-DISPUTE-RESOLVED       (err u119))
(define-constant ERR-AMENITY-INACTIVE       (err u120))

;; Proposal types
(define-constant PROPOSAL-TYPE-RULE    u1) ;; Add/amend a community rule
(define-constant PROPOSAL-TYPE-AMENITY u2) ;; Add/amend an amenity policy
(define-constant PROPOSAL-TYPE-BUDGET  u3) ;; Approve a community budget item
(define-constant PROPOSAL-TYPE-GENERAL u4) ;; General community resolution

;; Proposal statuses
(define-constant STATUS-ACTIVE   u1)
(define-constant STATUS-PASSED   u2)
(define-constant STATUS-REJECTED u3)
(define-constant STATUS-EXECUTED u4)

;; Dispute statuses
(define-constant DISPUTE-OPEN     u1)
(define-constant DISPUTE-REVIEWED u2)
(define-constant DISPUTE-RESOLVED u3)

;; Governance defaults (configurable by owner)
(define-constant DEFAULT-VOTING-PERIOD u1440)  ;; ~10 days at 144 blocks/day
(define-constant DEFAULT-QUORUM-PCT    u50)    ;; 50% of tenants must vote
(define-constant DEFAULT-APPROVAL-PCT  u60)    ;; 60% of decisive votes must approve

;; Booking limits
(define-constant MAX-BOOKING-DURATION u48)     ;; max hour-slots per booking

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var tenant-count   uint u0)
(define-data-var proposal-count uint u0)
(define-data-var rule-count     uint u0)
(define-data-var amenity-count  uint u0)
(define-data-var booking-count  uint u0)
(define-data-var dispute-count  uint u0)

(define-data-var voting-period  uint DEFAULT-VOTING-PERIOD)
(define-data-var quorum-pct     uint DEFAULT-QUORUM-PCT)
(define-data-var approval-pct   uint DEFAULT-APPROVAL-PCT)

(define-data-var community-name (string-ascii 64) "LeaseGov Community")
(define-data-var community-fund uint u0)   ;; accumulated micro-STX

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Tenant registry
(define-map tenants
  { tenant: principal }
  {
    unit-number:    (string-ascii 16),
    display-name:   (string-ascii 64),
    joined-at:      uint,
    is-active:      bool,
    reputation:     uint,   ;; 0-100 score
    proposals-made: uint,
    votes-cast:     uint
  }
)

;; Sequential tenant index for quorum counting
(define-map tenant-by-index
  { index: uint }
  { tenant: principal }
)

;; Proposals
(define-map proposals
  { proposal-id: uint }
  {
    proposer:       principal,
    proposal-type:  uint,
    title:          (string-ascii 64),
    description:    (string-ascii 256),
    payload-ref:    (string-ascii 128),  ;; IPFS CID or URL to full document
    created-at:     uint,
    voting-ends-at: uint,
    status:         uint,
    yes-votes:      uint,
    no-votes:       uint,
    abstain-votes:  uint,
    executed-at:    uint
  }
)

;; Vote records - one per (proposal, voter)
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    choice:  uint,   ;; 1=yes  2=no  3=abstain
    cast-at: uint
  }
)

;; Community rules (living document updated by enacted proposals)
(define-map rules
  { rule-id: uint }
  {
    title:       (string-ascii 64),
    description: (string-ascii 256),
    category:    (string-ascii 32),
    is-active:   bool,
    enacted-at:  uint,
    proposal-id: uint
  }
)

;; Shared amenities (spaces and facilities)
(define-map amenities
  { amenity-id: uint }
  {
    name:             (string-ascii 64),
    description:      (string-ascii 256),
    location:         (string-ascii 64),
    is-active:        bool,
    requires-booking: bool,
    max-capacity:     uint,
    booking-fee:      uint,   ;; micro-STX per hour-slot
    proposal-id:      uint
  }
)

;; Amenity bookings
(define-map bookings
  { booking-id: uint }
  {
    amenity-id:   uint,
    tenant:       principal,
    start-slot:   uint,   ;; hour-granularity slot number
    end-slot:     uint,
    purpose:      (string-ascii 128),
    fee-paid:     uint,
    is-cancelled: bool,
    created-at:   uint
  }
)

;; Slot lock map - one entry per occupied hour-slot per amenity
(define-map booking-slots
  { amenity-id: uint, hour-slot: uint }
  { booking-id: uint }
)

;; Tenant disputes / grievances
(define-map disputes
  { dispute-id: uint }
  {
    complainant:  principal,
    respondent:   principal,
    rule-id:      uint,      ;; 0 = general (no specific rule cited)
    description:  (string-ascii 256),
    evidence-ref: (string-ascii 128),
    status:       uint,
    filed-at:     uint,
    resolved-at:  uint,
    resolution:   (string-ascii 256),
    mediator:     principal
  }
)

;; Vote delegation: tenant -> delegate
(define-map delegates
  { tenant: principal }
  { delegate: principal }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-tenant (addr principal))
  (match (map-get? tenants { tenant: addr })
    info (get is-active info)
    false
  )
)

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (calculate-quorum)
  (let ((total (var-get tenant-count)))
    (if (is-eq total u0)
      u0
      (/ (* total (var-get quorum-pct)) u100)
    )
  )
)

(define-private (increment-tenant-proposals (addr principal))
  (match (map-get? tenants { tenant: addr })
    info (map-set tenants
           { tenant: addr }
           (merge info { proposals-made: (+ (get proposals-made info) u1) }))
    false
  )
)

(define-private (increment-tenant-votes (addr principal))
  (match (map-get? tenants { tenant: addr })
    info (map-set tenants
           { tenant: addr }
           (merge info { votes-cast: (+ (get votes-cast info) u1) }))
    false
  )
)

;; ============================================================
;; ADMIN FUNCTIONS
;; ============================================================

;; Update the community display name
(define-public (set-community-name (name (string-ascii 64)))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (ok (var-set community-name name))
  )
)

;; Adjust governance parameters
(define-public (set-governance-params
    (new-voting-period uint)
    (new-quorum-pct    uint)
    (new-approval-pct  uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (and (> new-voting-period u0) (<= new-voting-period u14400)) ERR-INVALID-PARAM)
    (asserts! (and (>= new-quorum-pct u1) (<= new-quorum-pct u100))        ERR-INVALID-PARAM)
    (asserts! (and (>= new-approval-pct u1) (<= new-approval-pct u100))    ERR-INVALID-PARAM)
    (var-set voting-period  new-voting-period)
    (var-set quorum-pct     new-quorum-pct)
    (var-set approval-pct   new-approval-pct)
    (ok true)
  )
)

;; Mark a tenant as inactive (e.g., they moved out)
(define-public (deactivate-tenant (addr principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? tenants { tenant: addr })
      info (ok (map-set tenants { tenant: addr } (merge info { is-active: false })))
      ERR-NOT-TENANT
    )
  )
)

;; Reactivate a previously deactivated tenant
(define-public (reactivate-tenant (addr principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? tenants { tenant: addr })
      info (ok (map-set tenants { tenant: addr } (merge info { is-active: true })))
      ERR-NOT-TENANT
    )
  )
)

;; ============================================================
;; TENANT REGISTRATION
;; ============================================================

;; Owner registers a new tenant
(define-public (register-tenant
    (addr         principal)
    (unit-number  (string-ascii 16))
    (display-name (string-ascii 64)))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? tenants { tenant: addr })) ERR-ALREADY-TENANT)
    (asserts! (> (len unit-number)  u0) ERR-INVALID-PARAM)
    (asserts! (> (len display-name) u0) ERR-INVALID-PARAM)
    (let ((idx (var-get tenant-count)))
      (map-set tenants
        { tenant: addr }
        {
          unit-number:    unit-number,
          display-name:   display-name,
          joined-at:      stacks-block-height,
          is-active:      true,
          reputation:     u75,
          proposals-made: u0,
          votes-cast:     u0
        }
      )
      (map-set tenant-by-index { index: idx } { tenant: addr })
      (var-set tenant-count (+ idx u1))
      (ok idx)
    )
  )
)

;; Tenant updates their own display name
(define-public (update-display-name (display-name (string-ascii 64)))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts! (> (len display-name) u0) ERR-INVALID-PARAM)
    (match (map-get? tenants { tenant: tx-sender })
      info (ok (map-set tenants
                  { tenant: tx-sender }
                  (merge info { display-name: display-name })))
      ERR-NOT-TENANT
    )
  )
)

;; ============================================================
;; DELEGATION
;; ============================================================

;; Delegate your vote to another active tenant
(define-public (delegate-vote (to principal))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts! (is-tenant to)        ERR-NOT-TENANT)
    (asserts! (not (is-eq tx-sender to)) ERR-INVALID-PARAM)
    (ok (map-set delegates { tenant: tx-sender } { delegate: to }))
  )
)

;; Remove an existing delegation
(define-public (revoke-delegation)
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (ok (map-delete delegates { tenant: tx-sender }))
  )
)

;; ============================================================
;; PROPOSALS
;; ============================================================

;; Create a new governance proposal
(define-public (create-proposal
    (proposal-type uint)
    (title         (string-ascii 64))
    (description   (string-ascii 256))
    (payload-ref   (string-ascii 128)))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts!
      (or (is-eq proposal-type PROPOSAL-TYPE-RULE)
          (or (is-eq proposal-type PROPOSAL-TYPE-AMENITY)
              (or (is-eq proposal-type PROPOSAL-TYPE-BUDGET)
                  (is-eq proposal-type PROPOSAL-TYPE-GENERAL))))
      ERR-INVALID-PARAM)
    (asserts! (> (len title)       u0) ERR-INVALID-PARAM)
    (asserts! (> (len description) u0) ERR-INVALID-PARAM)
    (let
      (
        (pid     (var-get proposal-count))
        (ends-at (+ stacks-block-height (var-get voting-period)))
      )
      (map-set proposals
        { proposal-id: pid }
        {
          proposer:       tx-sender,
          proposal-type:  proposal-type,
          title:          title,
          description:    description,
          payload-ref:    payload-ref,
          created-at:     stacks-block-height,
          voting-ends-at: ends-at,
          status:         STATUS-ACTIVE,
          yes-votes:      u0,
          no-votes:       u0,
          abstain-votes:  u0,
          executed-at:    u0
        }
      )
      (var-set proposal-count (+ pid u1))
      (increment-tenant-proposals tx-sender)
      (ok pid)
    )
  )
)

;; Cast a vote on an active proposal  (1=yes  2=no  3=abstain)
(define-public (cast-vote (proposal-id uint) (choice uint))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts!
      (or (is-eq choice u1) (or (is-eq choice u2) (is-eq choice u3)))
      ERR-INVALID-PARAM)
    (asserts!
      (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
      ERR-ALREADY-VOTED)
    (match (map-get? proposals { proposal-id: proposal-id })
      prop
      (begin
        (asserts! (is-eq (get status prop) STATUS-ACTIVE)             ERR-PROPOSAL-ACTIVE)
        (asserts! (< stacks-block-height (get voting-ends-at prop))   ERR-PROPOSAL-EXPIRED)
        (map-set votes
          { proposal-id: proposal-id, voter: tx-sender }
          { choice: choice, cast-at: stacks-block-height }
        )
        (map-set proposals
          { proposal-id: proposal-id }
          (merge prop
            {
              yes-votes:
                (if (is-eq choice u1)
                  (+ (get yes-votes prop) u1)
                  (get yes-votes prop)),
              no-votes:
                (if (is-eq choice u2)
                  (+ (get no-votes prop) u1)
                  (get no-votes prop)),
              abstain-votes:
                (if (is-eq choice u3)
                  (+ (get abstain-votes prop) u1)
                  (get abstain-votes prop))
            }
          )
        )
        (increment-tenant-votes tx-sender)
        (ok true)
      )
      ERR-PROPOSAL-NOT-FOUND
    )
  )
)

;; Finalize a proposal after its voting window closes
(define-public (finalize-proposal (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    prop
    (begin
      (asserts! (is-eq (get status prop) STATUS-ACTIVE)            ERR-PROPOSAL-ACTIVE)
      (asserts! (>= stacks-block-height (get voting-ends-at prop)) ERR-VOTE-PERIOD-OPEN)
      (let
        (
          (yes-count      (get yes-votes prop))
          (no-count       (get no-votes prop))
          (abstain-count  (get abstain-votes prop))
          (total-votes    (+ (+ (get yes-votes prop) (get no-votes prop)) (get abstain-votes prop)))
          (quorum-needed  (calculate-quorum))
          (decisive-votes (+ (get yes-votes prop) (get no-votes prop)))
        )
        (let
          (
            (new-status
              (if (< total-votes quorum-needed)
                STATUS-REJECTED  ;; quorum not reached
                (if (is-eq decisive-votes u0)
                  STATUS-REJECTED  ;; only abstentions
                  (if (>= (* yes-count u100)
                          (* decisive-votes (var-get approval-pct)))
                    STATUS-PASSED
                    STATUS-REJECTED
                  )
                )
              )
            )
          )
          (map-set proposals
            { proposal-id: proposal-id }
            (merge prop { status: new-status })
          )
          (ok new-status)
        )
      )
    )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; ============================================================
;; COMMUNITY RULES
;; ============================================================

;; Enact a rule from a successfully passed rule proposal
(define-public (enact-rule
    (proposal-id uint)
    (title        (string-ascii 64))
    (description  (string-ascii 256))
    (category     (string-ascii 32)))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts! (> (len title) u0)       ERR-INVALID-PARAM)
    (asserts! (> (len description) u0) ERR-INVALID-PARAM)
    (match (map-get? proposals { proposal-id: proposal-id })
      prop
      (begin
        (asserts! (is-eq (get proposal-type prop) PROPOSAL-TYPE-RULE) ERR-INVALID-PARAM)
        (asserts! (is-eq (get status prop) STATUS-PASSED)             ERR-PROPOSAL-REJECTED)
        (asserts! (is-eq (get executed-at prop) u0)                   ERR-ALREADY-EXECUTED)
        (let ((rid (var-get rule-count)))
          (map-set rules
            { rule-id: rid }
            {
              title:       title,
              description: description,
              category:    category,
              is-active:   true,
              enacted-at:  stacks-block-height,
              proposal-id: proposal-id
            }
          )
          (map-set proposals
            { proposal-id: proposal-id }
            (merge prop { status: STATUS-EXECUTED, executed-at: stacks-block-height })
          )
          (var-set rule-count (+ rid u1))
          (ok rid)
        )
      )
      ERR-PROPOSAL-NOT-FOUND
    )
  )
)

;; Owner can deactivate an outdated/superseded rule
(define-public (deactivate-rule (rule-id uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? rules { rule-id: rule-id })
      rule (ok (map-set rules
                  { rule-id: rule-id }
                  (merge rule { is-active: false })))
      ERR-RULE-NOT-FOUND
    )
  )
)

;; ============================================================
;; AMENITIES
;; ============================================================

;; Add a new shared amenity.
;; Owner can bootstrap (proposal-id = 0); tenants must supply a passed amenity proposal.
(define-public (add-amenity
    (proposal-id      uint)
    (name             (string-ascii 64))
    (description      (string-ascii 256))
    (location         (string-ascii 64))
    (requires-booking bool)
    (max-capacity     uint)
    (booking-fee      uint))
  (begin
    (asserts! (or (is-owner) (is-tenant tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0)   ERR-INVALID-PARAM)
    (asserts! (> max-capacity u0) ERR-INVALID-PARAM)
    ;; Non-owners must reference a passed amenity proposal
    (asserts!
      (or
        (is-owner)
        (match (map-get? proposals { proposal-id: proposal-id })
          p (and (is-eq (get proposal-type p) PROPOSAL-TYPE-AMENITY)
                 (and (is-eq (get status p) STATUS-PASSED)
                      (is-eq (get executed-at p) u0)))
          false
        )
      )
      ERR-PROPOSAL-REJECTED
    )
    (let ((aid (var-get amenity-count)))
      (map-set amenities
        { amenity-id: aid }
        {
          name:             name,
          description:      description,
          location:         location,
          is-active:        true,
          requires-booking: requires-booking,
          max-capacity:     max-capacity,
          booking-fee:      booking-fee,
          proposal-id:      proposal-id
        }
      )
      ;; Mark proposal executed when a tenant (not owner) calls this
      (if (not (is-owner))
        (match (map-get? proposals { proposal-id: proposal-id })
          p (map-set proposals
               { proposal-id: proposal-id }
               (merge p { status: STATUS-EXECUTED, executed-at: stacks-block-height }))
          false
        )
        false
      )
      (var-set amenity-count (+ aid u1))
      (ok aid)
    )
  )
)

;; Toggle an amenity active/inactive
(define-public (set-amenity-active (amenity-id uint) (active bool))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? amenities { amenity-id: amenity-id })
      amenity (ok (map-set amenities
                    { amenity-id: amenity-id }
                    (merge amenity { is-active: active })))
      ERR-AMENITY-NOT-FOUND
    )
  )
)

;; ============================================================
;; BOOKINGS
;; ============================================================

;; Reserve an amenity for a range of hour-slots.
;; hour-slot = approximate block-height / 6  (assumes ~10-min blocks -> ~1 hr per 6 blocks)
(define-public (book-amenity
    (amenity-id uint)
    (start-slot uint)
    (end-slot   uint)
    (purpose    (string-ascii 128)))
  (begin
    (asserts! (is-tenant tx-sender) ERR-NOT-TENANT)
    (asserts! (> end-slot start-slot) ERR-INVALID-PARAM)
    (asserts! (<= (- end-slot start-slot) MAX-BOOKING-DURATION) ERR-INVALID-PARAM)
    ;; Booking must be in the future
    (asserts! (> start-slot (/ stacks-block-height u6)) ERR-INVALID-PARAM)
    (match (map-get? amenities { amenity-id: amenity-id })
      amenity
      (begin
        (asserts! (get is-active amenity)        ERR-AMENITY-INACTIVE)
        (asserts! (get requires-booking amenity) ERR-INVALID-PARAM)
        ;; Check first and last slots for conflicts (spot-check)
        (asserts!
          (is-none (map-get? booking-slots
                     { amenity-id: amenity-id, hour-slot: start-slot }))
          ERR-BOOKING-CONFLICT)
        (asserts!
          (is-none (map-get? booking-slots
                     { amenity-id: amenity-id, hour-slot: (- end-slot u1) }))
          ERR-BOOKING-CONFLICT)
        (let
          (
            (bid      (var-get booking-count))
            (duration (- end-slot start-slot))
            (fee      (* duration (get booking-fee amenity)))
          )
          ;; Collect booking fee if applicable
          (if (> fee u0)
            (begin
              (try! (stx-transfer? fee tx-sender (as-contract tx-sender)))
              (var-set community-fund (+ (var-get community-fund) fee))
            )
            true
          )
          (map-set bookings
            { booking-id: bid }
            {
              amenity-id:   amenity-id,
              tenant:       tx-sender,
              start-slot:   start-slot,
              end-slot:     end-slot,
              purpose:      purpose,
              fee-paid:     fee,
              is-cancelled: false,
              created-at:   stacks-block-height
            }
          )
          ;; Lock boundary slots to prevent double-bookings
          (map-set booking-slots
            { amenity-id: amenity-id, hour-slot: start-slot }
            { booking-id: bid })
          (map-set booking-slots
            { amenity-id: amenity-id, hour-slot: (- end-slot u1) }
            { booking-id: bid })
          (var-set booking-count (+ bid u1))
          (ok bid)
        )
      )
      ERR-AMENITY-NOT-FOUND
    )
  )
)

;; Cancel a booking. Tenants cancel their own; owner can cancel any.
;; Full refund is issued if the booking start-slot has not yet begun.
(define-public (cancel-booking (booking-id uint))
  (match (map-get? bookings { booking-id: booking-id })
    booking
    (begin
      (asserts!
        (or (is-owner) (is-eq tx-sender (get tenant booking)))
        ERR-NOT-BOOKING-OWNER)
      (asserts! (not (get is-cancelled booking)) ERR-INVALID-PARAM)
      ;; Refund if not yet started
      (if (and (> (get fee-paid booking) u0)
               (> (get start-slot booking) (/ stacks-block-height u6)))
        (begin
          (try! (as-contract
                  (stx-transfer?
                    (get fee-paid booking)
                    tx-sender
                    (get tenant booking))))
          (var-set community-fund
            (- (var-get community-fund) (get fee-paid booking)))
        )
        true
      )
      ;; Release locked slots
      (map-delete booking-slots
        { amenity-id: (get amenity-id booking),
          hour-slot:  (get start-slot booking) })
      (map-delete booking-slots
        { amenity-id: (get amenity-id booking),
          hour-slot:  (- (get end-slot booking) u1) })
      (ok (map-set bookings
            { booking-id: booking-id }
            (merge booking { is-cancelled: true })))
    )
    ERR-BOOKING-NOT-FOUND
  )
)

;; ============================================================
;; DISPUTES
;; ============================================================

;; File a dispute against another tenant for a rule violation or grievance
(define-public (file-dispute
    (respondent   principal)
    (rule-id      uint)
    (description  (string-ascii 256))
    (evidence-ref (string-ascii 128)))
  (begin
    (asserts! (is-tenant tx-sender)  ERR-NOT-TENANT)
    (asserts! (is-tenant respondent) ERR-NOT-TENANT)
    (asserts! (not (is-eq tx-sender respondent)) ERR-INVALID-PARAM)
    (asserts! (> (len description) u0)           ERR-INVALID-PARAM)
    (let ((did (var-get dispute-count)))
      (map-set disputes
        { dispute-id: did }
        {
          complainant:  tx-sender,
          respondent:   respondent,
          rule-id:      rule-id,
          description:  description,
          evidence-ref: evidence-ref,
          status:       DISPUTE-OPEN,
          filed-at:     stacks-block-height,
          resolved-at:  u0,
          resolution:   "",
          mediator:     CONTRACT-OWNER
        }
      )
      (var-set dispute-count (+ did u1))
      (ok did)
    )
  )
)

;; Owner assigns an active tenant as mediator and moves dispute to REVIEWED
(define-public (assign-mediator (dispute-id uint) (mediator principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-tenant mediator) ERR-NOT-TENANT)
    (match (map-get? disputes { dispute-id: dispute-id })
      dispute
      (begin
        (asserts! (is-eq (get status dispute) DISPUTE-OPEN) ERR-DISPUTE-RESOLVED)
        (ok (map-set disputes
              { dispute-id: dispute-id }
              (merge dispute
                { mediator: mediator, status: DISPUTE-REVIEWED })))
      )
      ERR-DISPUTE-NOT-FOUND
    )
  )
)

;; Resolve a dispute (owner or assigned mediator).
;; Optionally reduce respondent reputation by 10 points.
(define-public (resolve-dispute
    (dispute-id          uint)
    (resolution          (string-ascii 256))
    (penalize-respondent bool))
  (match (map-get? disputes { dispute-id: dispute-id })
    dispute
    (begin
      (asserts! (not (is-eq (get status dispute) DISPUTE-RESOLVED)) ERR-DISPUTE-RESOLVED)
      (asserts!
        (or (is-owner) (is-eq tx-sender (get mediator dispute)))
        ERR-NOT-AUTHORIZED)
      (asserts! (> (len resolution) u0) ERR-INVALID-PARAM)
      (if penalize-respondent
        (match (map-get? tenants { tenant: (get respondent dispute) })
          rinfo
          (map-set tenants
            { tenant: (get respondent dispute) }
            (merge rinfo
              { reputation: (if (>= (get reputation rinfo) u10)
                               (- (get reputation rinfo) u10)
                               u0) }))
          false
        )
        false
      )
      (ok (map-set disputes
            { dispute-id: dispute-id }
            (merge dispute
              {
                status:      DISPUTE-RESOLVED,
                resolved-at: stacks-block-height,
                resolution:  resolution
              })))
    )
    ERR-DISPUTE-NOT-FOUND
  )
)

;; ============================================================
;; COMMUNITY FUND
;; ============================================================

;; Any address can donate STX to the community fund
(define-public (contribute-to-fund (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-PARAM)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set community-fund (+ (var-get community-fund) amount))
    (ok (var-get community-fund))
  )
)

;; Owner releases funds to a payee, backed by a passed budget proposal
(define-public (release-funds
    (proposal-id uint)
    (payee       principal)
    (amount      uint))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0)                        ERR-INVALID-PARAM)
    (asserts! (<= amount (var-get community-fund)) ERR-INVALID-PARAM)
    (match (map-get? proposals { proposal-id: proposal-id })
      prop
      (begin
        (asserts! (is-eq (get proposal-type prop) PROPOSAL-TYPE-BUDGET) ERR-INVALID-PARAM)
        (asserts! (is-eq (get status prop) STATUS-PASSED)               ERR-PROPOSAL-REJECTED)
        (asserts! (is-eq (get executed-at prop) u0)                     ERR-ALREADY-EXECUTED)
        (try! (as-contract (stx-transfer? amount tx-sender payee)))
        (var-set community-fund (- (var-get community-fund) amount))
        (map-set proposals
          { proposal-id: proposal-id }
          (merge prop { status: STATUS-EXECUTED, executed-at: stacks-block-height })
        )
        (ok true)
      )
      ERR-PROPOSAL-NOT-FOUND
    )
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-community-info)
  {
    name:           (var-get community-name),
    tenant-count:   (var-get tenant-count),
    proposal-count: (var-get proposal-count),
    rule-count:     (var-get rule-count),
    amenity-count:  (var-get amenity-count),
    booking-count:  (var-get booking-count),
    dispute-count:  (var-get dispute-count),
    community-fund: (var-get community-fund),
    voting-period:  (var-get voting-period),
    quorum-pct:     (var-get quorum-pct),
    approval-pct:   (var-get approval-pct),
    current-block:  stacks-block-height
  }
)

(define-read-only (get-tenant (addr principal))
  (map-get? tenants { tenant: addr })
)

(define-read-only (get-tenant-by-index (index uint))
  (map-get? tenant-by-index { index: index })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-rule (rule-id uint))
  (map-get? rules { rule-id: rule-id })
)

(define-read-only (get-amenity (amenity-id uint))
  (map-get? amenities { amenity-id: amenity-id })
)

(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-delegate (tenant principal))
  (map-get? delegates { tenant: tenant })
)

(define-read-only (is-slot-available (amenity-id uint) (hour-slot uint))
  (is-none (map-get? booking-slots
              { amenity-id: amenity-id, hour-slot: hour-slot }))
)

(define-read-only (check-quorum (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    prop
    (let
      (
        (yes-count     (get yes-votes prop))
        (no-count      (get no-votes prop))
        (abstain-count (get abstain-votes prop))
        (total-votes   (+ (+ (get yes-votes prop) (get no-votes prop))
                          (get abstain-votes prop)))
        (quorum-needed (calculate-quorum))
        (decisive      (+ (get yes-votes prop) (get no-votes prop)))
      )
      (ok {
        yes-votes:      yes-count,
        no-votes:       no-count,
        abstain-votes:  abstain-count,
        total-votes:    total-votes,
        quorum-needed:  quorum-needed,
        quorum-met:     (>= total-votes quorum-needed),
        approval-met:
          (if (> decisive u0)
            (>= (* yes-count u100)
                (* decisive (var-get approval-pct)))
            false),
        voting-ends-at: (get voting-ends-at prop),
        blocks-remaining:
          (if (< stacks-block-height (get voting-ends-at prop))
            (- (get voting-ends-at prop) stacks-block-height)
            u0)
      })
    )
    ERR-PROPOSAL-NOT-FOUND
  )
)

(define-read-only (get-tenant-reputation (addr principal))
  (match (map-get? tenants { tenant: addr })
    info (ok (get reputation info))
    ERR-NOT-TENANT
  )
)

(define-read-only (get-current-block)
  stacks-block-height
)
