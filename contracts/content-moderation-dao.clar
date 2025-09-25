;; Content Moderation DAO
;; Manage content reviews, incentivize moderators, and maintain platform governance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-INSUFFICIENT-STAKE (err u103))
(define-constant ERR-ALREADY-REVIEWED (err u104))
(define-constant ERR-REVIEW-PERIOD-EXPIRED (err u105))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u106))
(define-constant ERR-CONTENT-ALREADY-DECIDED (err u107))
(define-constant ERR-INVALID-STATUS (err u108))
(define-constant ERR-VOTING-CLOSED (err u109))
(define-constant ERR-INSUFFICIENT-BALANCE (err u110))

;; Data Variables
(define-data-var next-content-id uint u1)
(define-data-var next-review-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var min-moderator-stake uint u5000000) ;; 5 STX
(define-data-var min-reputation-score uint u50)
(define-data-var review-period uint u1008) ;; ~1 week
(define-data-var consensus-threshold uint u60) ;; 60% agreement
(define-data-var reward-pool uint u0)

;; Data Maps

;; Content items submitted for moderation
(define-map content-items
    { content-id: uint }
    {
        submitter: principal,
        content-hash: (string-ascii 64),
        content-type: (string-ascii 20), ;; "text", "image", "video", "audio"
        submission-date: uint,
        moderation-status: (string-ascii 20), ;; "pending", "approved", "rejected", "appealing"
        total-reviews: uint,
        approval-votes: uint,
        rejection-votes: uint,
        review-deadline: uint,
        final-decision: (optional bool), ;; true = approved, false = rejected
        appeal-count: uint,
        category: (string-ascii 30)
    }
)

;; Content moderator profiles
(define-map moderators
    { moderator: principal }
    {
        registered: bool,
        name: (string-ascii 50),
        stake-amount: uint,
        reputation-score: uint,
        total-reviews: uint,
        accurate-reviews: uint,
        specializations: (list 3 (string-ascii 30)),
        registration-date: uint,
        is-active: bool,
        suspension-date: (optional uint)
    }
)

;; Individual moderation reviews
(define-map content-reviews
    { review-id: uint }
    {
        content-id: uint,
        reviewer: principal,
        decision: bool, ;; true = approve, false = reject
        confidence: uint, ;; 1-100 scale
        reasoning: (string-ascii 300),
        review-date: uint,
        weight: uint, ;; Based on reputation
        reward-earned: uint
    }
)

;; Track which moderators reviewed which content
(define-map review-assignments
    { content-id: uint, moderator: principal }
    { review-id: uint, assigned-date: uint }
)

;; Content appeal requests
(define-map content-appeals
    { content-id: uint, appeal-id: uint }
    {
        appellant: principal,
        appeal-reason: (string-ascii 500),
        additional-evidence: (string-ascii 200),
        appeal-date: uint,
        status: (string-ascii 20), ;; "submitted", "under-review", "resolved"
        resolution: (optional (string-ascii 300)),
        resolver: (optional principal)
    }
)

;; Governance proposals for platform changes
(define-map governance-proposals
    { proposal-id: uint }
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        proposal-type: (string-ascii 30), ;; "parameter-change", "guideline-update", "policy-change"
        voting-start: uint,
        voting-end: uint,
        votes-for: uint,
        votes-against: uint,
        total-voted-tokens: uint,
        status: (string-ascii 20), ;; "active", "passed", "rejected", "executed"
        execution-date: (optional uint)
    }
)

;; Governance votes by token holders
(define-map proposal-votes
    { proposal-id: uint, voter: principal }
    {
        vote: bool, ;; true = for, false = against
        voting-power: uint,
        vote-date: uint
    }
)

;; Platform moderation guidelines
(define-map moderation-guidelines
    { category: (string-ascii 30) }
    {
        description: (string-ascii 500),
        severity-levels: (list 4 (string-ascii 20)),
        required-evidence: (string-ascii 200),
        review-criteria: (string-ascii 300),
        last-updated: uint,
        version: uint
    }
)

;; Moderator rewards and earnings
(define-map moderator-rewards
    { moderator: principal }
    {
        total-earned: uint,
        pending-rewards: uint,
        last-claim: uint,
        accuracy-bonus: uint,
        participation-bonus: uint
    }
)

;; Platform statistics and metrics
(define-map platform-stats
    { metric-date: uint }
    {
        total-content-reviewed: uint,
        content-approved: uint,
        content-rejected: uint,
        active-moderators: uint,
        average-review-time: uint,
        appeals-filed: uint,
        appeals-upheld: uint
    }
)

;; Read-only functions

;; Get content item details
(define-read-only (get-content-details (content-id uint))
    (map-get? content-items { content-id: content-id })
)

;; Get moderator profile
(define-read-only (get-moderator-info (moderator principal))
    (map-get? moderators { moderator: moderator })
)

;; Get review details
(define-read-only (get-review-details (review-id uint))
    (map-get? content-reviews { review-id: review-id })
)

;; Check if moderator has reviewed content
(define-read-only (has-reviewed-content (content-id uint) (moderator principal))
    (is-some (map-get? review-assignments { content-id: content-id, moderator: moderator }))
)

;; Calculate moderator accuracy rate
(define-read-only (get-moderator-accuracy (moderator principal))
    (match (get-moderator-info moderator)
        mod-data
        (let ((total-reviews (get total-reviews mod-data))
              (accurate-reviews (get accurate-reviews mod-data)))
            (if (> total-reviews u0)
                (/ (* accurate-reviews u100) total-reviews)
                u0
            )
        )
        u0
    )
)

;; Get content consensus percentage
(define-read-only (get-content-consensus (content-id uint))
    (match (get-content-details content-id)
        content-data
        (let ((total-reviews (get total-reviews content-data))
              (approval-votes (get approval-votes content-data)))
            (if (> total-reviews u0)
                (/ (* approval-votes u100) total-reviews)
                u0
            )
        )
        u0
    )
)

;; Check if content review period is active
(define-read-only (is-review-period-active (content-id uint))
    (match (get-content-details content-id)
        content-data
        (and
            (is-eq (get moderation-status content-data) "pending")
            (< block-height (get review-deadline content-data))
        )
        false
    )
)

;; Get governance proposal details
(define-read-only (get-proposal-details (proposal-id uint))
    (map-get? governance-proposals { proposal-id: proposal-id })
)

;; Public functions

;; Register as a content moderator
(define-public (register-moderator (name (string-ascii 50)) (specializations (list 3 (string-ascii 30))))
    (let ((existing-moderator (map-get? moderators { moderator: tx-sender })))
        (if (is-some existing-moderator)
            ERR-NOT-FOUND ;; Already registered
            (begin
                ;; Require minimum stake
                (try! (stx-transfer? (var-get min-moderator-stake) tx-sender (as-contract tx-sender)))
                
                ;; Create moderator profile
                (map-set moderators
                    { moderator: tx-sender }
                    {
                        registered: true,
                        name: name,
                        stake-amount: (var-get min-moderator-stake),
                        reputation-score: u75, ;; Starting reputation
                        total-reviews: u0,
                        accurate-reviews: u0,
                        specializations: specializations,
                        registration-date: block-height,
                        is-active: true,
                        suspension-date: none
                    }
                )
                
                ;; Initialize rewards tracking
                (map-set moderator-rewards
                    { moderator: tx-sender }
                    {
                        total-earned: u0,
                        pending-rewards: u0,
                        last-claim: block-height,
                        accuracy-bonus: u0,
                        participation-bonus: u0
                    }
                )
                
                (ok true)
            )
        )
    )
)

;; Submit content for moderation
(define-public (submit-content (content-hash (string-ascii 64)) (content-type (string-ascii 20)) (category (string-ascii 30)))
    (let ((content-id (var-get next-content-id))
          (review-deadline (+ block-height (var-get review-period))))
        
        ;; Validate inputs
        (asserts! (> (len content-hash) u0) ERR-INVALID-INPUT)
        
        ;; Create content record
        (map-set content-items
            { content-id: content-id }
            {
                submitter: tx-sender,
                content-hash: content-hash,
                content-type: content-type,
                submission-date: block-height,
                moderation-status: "pending",
                total-reviews: u0,
                approval-votes: u0,
                rejection-votes: u0,
                review-deadline: review-deadline,
                final-decision: none,
                appeal-count: u0,
                category: category
            }
        )
        
        ;; Increment content ID
        (var-set next-content-id (+ content-id u1))
        
        (ok content-id)
    )
)

;; Submit content review
(define-public (submit-review (content-id uint) (decision bool) (confidence uint) (reasoning (string-ascii 300)))
    (let ((review-id (var-get next-review-id))
          (moderator-info (unwrap! (get-moderator-info tx-sender) ERR-NOT-FOUND))
          (content-data (unwrap! (get-content-details content-id) ERR-NOT-FOUND)))
        
        ;; Check moderator eligibility
        (asserts! (get is-active moderator-info) ERR-NOT-AUTHORIZED)
        (asserts! (>= (get reputation-score moderator-info) (var-get min-reputation-score)) ERR-INSUFFICIENT-REPUTATION)
        
        ;; Check review period is active
        (asserts! (is-review-period-active content-id) ERR-REVIEW-PERIOD-EXPIRED)
        
        ;; Check if already reviewed
        (asserts! (not (has-reviewed-content content-id tx-sender)) ERR-ALREADY-REVIEWED)
        
        ;; Validate confidence score
        (asserts! (and (>= confidence u1) (<= confidence u100)) ERR-INVALID-INPUT)
        
        ;; Calculate review weight based on reputation
        (let ((review-weight (+ u1 (/ (get reputation-score moderator-info) u50))))
            
            ;; Create review record
            (map-set content-reviews
                { review-id: review-id }
                {
                    content-id: content-id,
                    reviewer: tx-sender,
                    decision: decision,
                    confidence: confidence,
                    reasoning: reasoning,
                    review-date: block-height,
                    weight: review-weight,
                    reward-earned: u0
                }
            )
            
            ;; Track assignment
            (map-set review-assignments
                { content-id: content-id, moderator: tx-sender }
                { review-id: review-id, assigned-date: block-height }
            )
            
            ;; Update content vote counts
            (try! (update-content-votes content-id decision review-weight))
            
            ;; Update moderator statistics
            (map-set moderators
                { moderator: tx-sender }
                (merge moderator-info {
                    total-reviews: (+ (get total-reviews moderator-info) u1)
                })
            )
            
            ;; Increment review ID
            (var-set next-review-id (+ review-id u1))
            
            (ok review-id)
        )
    )
)

;; Finalize content moderation decision
(define-public (finalize-content-decision (content-id uint))
    (let ((content-data (unwrap! (get-content-details content-id) ERR-NOT-FOUND)))
        
        ;; Check if review period has ended
        (asserts! (>= block-height (get review-deadline content-data)) ERR-VOTING-CLOSED)
        (asserts! (is-eq (get moderation-status content-data) "pending") ERR-CONTENT-ALREADY-DECIDED)
        
        ;; Calculate consensus
        (let ((consensus-pct (get-content-consensus content-id))
              (is-approved (>= consensus-pct (var-get consensus-threshold))))
            
            ;; Update content status
            (map-set content-items
                { content-id: content-id }
                (merge content-data {
                    moderation-status: (if is-approved "approved" "rejected"),
                    final-decision: (some is-approved)
                })
            )
            
            ;; Distribute rewards to accurate reviewers
            (unwrap! (distribute-review-rewards content-id is-approved) ERR-INVALID-INPUT)
            
            (ok is-approved)
        )
    )
)

;; Submit content appeal
(define-public (submit-appeal (content-id uint) (appeal-reason (string-ascii 500)) (additional-evidence (string-ascii 200)))
    (let ((content-data (unwrap! (get-content-details content-id) ERR-NOT-FOUND))
          (appeal-id (get appeal-count content-data)))
        
        ;; Check if content decision can be appealed
        (asserts! (is-some (get final-decision content-data)) ERR-INVALID-STATUS)
        (asserts! (is-eq (get submitter content-data) tx-sender) ERR-NOT-AUTHORIZED)
        
        ;; Create appeal record
        (map-set content-appeals
            { content-id: content-id, appeal-id: appeal-id }
            {
                appellant: tx-sender,
                appeal-reason: appeal-reason,
                additional-evidence: additional-evidence,
                appeal-date: block-height,
                status: "submitted",
                resolution: none,
                resolver: none
            }
        )
        
        ;; Update content appeal count and status
        (map-set content-items
            { content-id: content-id }
            (merge content-data {
                appeal-count: (+ appeal-id u1),
                moderation-status: "appealing"
            })
        )
        
        (ok appeal-id)
    )
)

;; Create governance proposal
(define-public (create-proposal (title (string-ascii 100)) (description (string-ascii 500)) (proposal-type (string-ascii 30)))
    (let ((proposal-id (var-get next-proposal-id))
          (voting-end (+ block-height u1440))) ;; ~10 days
        
        ;; Check if proposer has sufficient reputation
        (let ((mod-data (unwrap! (get-moderator-info tx-sender) ERR-NOT-FOUND)))
            (asserts! (>= (get reputation-score mod-data) u80) ERR-INSUFFICIENT-REPUTATION)
            
            ;; Create proposal
            (map-set governance-proposals
                { proposal-id: proposal-id }
                {
                    proposer: tx-sender,
                    title: title,
                    description: description,
                    proposal-type: proposal-type,
                    voting-start: block-height,
                    voting-end: voting-end,
                    votes-for: u0,
                    votes-against: u0,
                    total-voted-tokens: u0,
                    status: "active",
                    execution-date: none
                }
            )
            
            ;; Increment proposal ID
            (var-set next-proposal-id (+ proposal-id u1))
            
            (ok proposal-id)
        )
    )
)

;; Vote on governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let ((proposal-data (unwrap! (get-proposal-details proposal-id) ERR-NOT-FOUND))
          (moderator-info (unwrap! (get-moderator-info tx-sender) ERR-NOT-FOUND)))
        
        ;; Check voting period is active
        (asserts! (is-eq (get status proposal-data) "active") ERR-VOTING-CLOSED)
        (asserts! (< block-height (get voting-end proposal-data)) ERR-VOTING-CLOSED)
        
        ;; Check if already voted
        (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-REVIEWED)
        
        ;; Calculate voting power based on stake
        (let ((voting-power (get stake-amount moderator-info)))
            
            ;; Record vote
            (map-set proposal-votes
                { proposal-id: proposal-id, voter: tx-sender }
                {
                    vote: vote,
                    voting-power: voting-power,
                    vote-date: block-height
                }
            )
            
            ;; Update proposal vote counts
            (map-set governance-proposals
                { proposal-id: proposal-id }
                (merge proposal-data {
                    votes-for: (if vote (+ (get votes-for proposal-data) voting-power) (get votes-for proposal-data)),
                    votes-against: (if vote (get votes-against proposal-data) (+ (get votes-against proposal-data) voting-power)),
                    total-voted-tokens: (+ (get total-voted-tokens proposal-data) voting-power)
                })
            )
            
            (ok true)
        )
    )
)

;; Private helper functions

;; Update content vote counts
(define-private (update-content-votes (content-id uint) (decision bool) (weight uint))
    (let ((content-data (unwrap! (get-content-details content-id) ERR-NOT-FOUND)))
        (map-set content-items
            { content-id: content-id }
            (merge content-data {
                total-reviews: (+ (get total-reviews content-data) weight),
                approval-votes: (if decision
                                  (+ (get approval-votes content-data) weight)
                                  (get approval-votes content-data)),
                rejection-votes: (if decision
                                   (get rejection-votes content-data)
                                   (+ (get rejection-votes content-data) weight))
            })
        )
        (ok true)
    )
)

;; Distribute rewards to accurate reviewers
(define-private (distribute-review-rewards (content-id uint) (correct-decision bool))
    ;; Simplified implementation - would iterate through reviews and reward accurate ones
    (ok true)
)

;; Administrative functions

;; Update minimum stake requirement
(define-public (update-min-stake (new-stake uint))
    (if (is-eq tx-sender CONTRACT-OWNER)
        (begin
            (var-set min-moderator-stake new-stake)
            (ok true)
        )
        ERR-NOT-AUTHORIZED
    )
)

;; Update consensus threshold
(define-public (update-consensus-threshold (new-threshold uint))
    (if (and (is-eq tx-sender CONTRACT-OWNER) (<= new-threshold u100))
        (begin
            (var-set consensus-threshold new-threshold)
            (ok true)
        )
        ERR-NOT-AUTHORIZED
    )
)


;; title: content-moderation-dao
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

