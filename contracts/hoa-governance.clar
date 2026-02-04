;; HOADao - On-Chain Homeowners Association Governance System
;; A decentralized governance platform for residential communities
;; Handles member registration, proposals, voting, and treasury management

;; ========================================
;; Constants
;; ========================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ALREADY_REGISTERED (err u101))
(define-constant ERR_NOT_REGISTERED (err u102))
(define-constant ERR_INVALID_STAKE (err u103))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u104))
(define-constant ERR_PROPOSAL_EXPIRED (err u105))
(define-constant ERR_ALREADY_VOTED (err u106))
(define-constant ERR_VOTING_NOT_ACTIVE (err u107))
(define-constant ERR_QUORUM_NOT_MET (err u108))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u109))
(define-constant ERR_ALREADY_EXECUTED (err u110))
(define-constant ERR_INSUFFICIENT_FUNDS (err u111))
(define-constant ERR_INVALID_AMOUNT (err u112))
(define-constant ERR_MEMBER_INACTIVE (err u113))
(define-constant ERR_INVALID_PROPOSAL_TYPE (err u114))
(define-constant ERR_VOTING_PERIOD_INVALID (err u115))

;; Proposal status constants
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PASSED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_EXECUTED u4)
(define-constant STATUS_EXPIRED u5)

;; Proposal types
(define-constant TYPE_STANDARD u1)
(define-constant TYPE_URGENT u2)
(define-constant TYPE_BUDGETARY u3)

;; Governance parameters
(define-constant QUORUM_PERCENTAGE u51) ;; 51% required for quorum
(define-constant MIN_VOTING_PERIOD u144) ;; ~1 day in blocks
(define-constant MAX_VOTING_PERIOD u4320) ;; ~30 days in blocks
(define-constant MAX_STAKE u10000) ;; 100.00% represented as 10000 basis points

;; ========================================
;; Data Variables
;; ========================================

(define-data-var proposal-counter uint u0)
(define-data-var total-registered-stake uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var admin principal CONTRACT_OWNER)
(define-data-var emergency-mode bool false)

;; ========================================
;; Data Maps
;; ========================================

;; Member information tracking
(define-map members
    principal
    {
        stake: uint,
        join-height: uint,
        active: bool,
        total-votes-cast: uint,
        fees-paid: uint,
        last-fee-payment: uint
    }
)

;; Proposal details
(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        proposal-type: uint,
        amount-requested: uint,
        start-block: uint,
        end-block: uint,
        yes-votes: uint,
        no-votes: uint,
        abstain-votes: uint,
        status: uint,
        executed-at: uint
    }
)

;; Vote tracking per member per proposal
(define-map votes
    {proposal-id: uint, voter: principal}
    {
        vote-weight: uint,
        vote-choice: uint, ;; 1=yes, 2=no, 3=abstain
        voted-at: uint
    }
)

;; Fee obligation tracking
(define-map fee-obligations
    principal
    {
        monthly-amount: uint,
        total-owed: uint,
        total-paid: uint,
        last-updated: uint
    }
)

;; Proposal execution records
(define-map execution-history
    uint
    {
        executed-by: principal,
        execution-block: uint,
        funds-transferred: uint,
        success: bool
    }
)

;; ========================================
;; Private Functions
;; ========================================

(define-private (calculate-quorum (total-stake uint))
    (/ (* total-stake QUORUM_PERCENTAGE) u100)
)

(define-private (is-proposal-active (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (and
                (is-eq (get status proposal) STATUS_ACTIVE)
                (<= stacks-block-height (get end-block proposal))
                (>= stacks-block-height (get start-block proposal))
            )
        false
    )
)

(define-private (calculate-vote-result (yes-votes uint) (no-votes uint) (total-votes uint))
    (if (> yes-votes no-votes)
        (if (>= total-votes (calculate-quorum (var-get total-registered-stake)))
            STATUS_PASSED
            STATUS_REJECTED
        )
        STATUS_REJECTED
    )
)

(define-private (is-valid-proposal-type (prop-type uint))
    (or
        (is-eq prop-type TYPE_STANDARD)
        (or
            (is-eq prop-type TYPE_URGENT)
            (is-eq prop-type TYPE_BUDGETARY)
        )
    )
)

(define-private (get-voting-period-by-type (prop-type uint))
    (if (is-eq prop-type TYPE_URGENT)
        u720  ;; ~5 days for urgent
        (if (is-eq prop-type TYPE_BUDGETARY)
            u2160  ;; ~15 days for budgetary
            u1440  ;; ~10 days for standard
        )
    )
)

;; ========================================
;; Public Functions - Member Management
;; ========================================

(define-public (register-member (member principal) (ownership-stake uint))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? members member)) ERR_ALREADY_REGISTERED)
        (asserts! (and (> ownership-stake u0) (<= ownership-stake MAX_STAKE)) ERR_INVALID_STAKE)
        
        (map-set members member {
            stake: ownership-stake,
            join-height: stacks-block-height,
            active: true,
            total-votes-cast: u0,
            fees-paid: u0,
            last-fee-payment: u0
        })
        
        (var-set total-registered-stake (+ (var-get total-registered-stake) ownership-stake))
        (ok true)
    )
)

(define-public (update-member-stake (member principal) (new-stake uint))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        (asserts! (and (> new-stake u0) (<= new-stake MAX_STAKE)) ERR_INVALID_STAKE)
        
        (match (map-get? members member)
            member-data
                (let
                    ((old-stake (get stake member-data)))
                    (map-set members member (merge member-data {stake: new-stake}))
                    (var-set total-registered-stake 
                        (+ (- (var-get total-registered-stake) old-stake) new-stake))
                    (ok true)
                )
            ERR_NOT_REGISTERED
        )
    )
)

(define-public (deactivate-member (member principal))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        
        (match (map-get? members member)
            member-data
                (begin
                    (map-set members member (merge member-data {active: false}))
                    (ok true)
                )
            ERR_NOT_REGISTERED
        )
    )
)

(define-public (reactivate-member (member principal))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        
        (match (map-get? members member)
            member-data
                (begin
                    (map-set members member (merge member-data {active: true}))
                    (ok true)
                )
            ERR_NOT_REGISTERED
        )
    )
)

;; ========================================
;; Public Functions - Proposal Management
;; ========================================

(define-public (create-proposal 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (proposal-type uint)
    (amount-requested uint)
)
    (let
        (
            (proposal-id (+ (var-get proposal-counter) u1))
            (voting-period (get-voting-period-by-type proposal-type))
        )
        
        (asserts! (is-valid-proposal-type proposal-type) ERR_INVALID_PROPOSAL_TYPE)
        
        (match (map-get? members tx-sender)
            member-data
                (begin
                    (asserts! (get active member-data) ERR_MEMBER_INACTIVE)
                    
                    (map-set proposals proposal-id {
                        proposer: tx-sender,
                        title: title,
                        description: description,
                        proposal-type: proposal-type,
                        amount-requested: amount-requested,
                        start-block: stacks-block-height,
                        end-block: (+ stacks-block-height voting-period),
                        yes-votes: u0,
                        no-votes: u0,
                        abstain-votes: u0,
                        status: STATUS_ACTIVE,
                        executed-at: u0
                    })
                    
                    (var-set proposal-counter proposal-id)
                    (ok proposal-id)
                )
            ERR_NOT_REGISTERED
        )
    )
)

(define-public (cast-vote (proposal-id uint) (vote-choice uint))
    (let
        (
            (voter tx-sender)
        )
        
        (asserts! (is-proposal-active proposal-id) ERR_VOTING_NOT_ACTIVE)
        (asserts! (is-none (map-get? votes {proposal-id: proposal-id, voter: voter})) ERR_ALREADY_VOTED)
        (asserts! (and (>= vote-choice u1) (<= vote-choice u3)) ERR_INVALID_AMOUNT)
        
        (match (map-get? members voter)
            member-data
                (begin
                    (asserts! (get active member-data) ERR_MEMBER_INACTIVE)
                    
                    (match (map-get? proposals proposal-id)
                        proposal
                            (let
                                (
                                    (vote-weight (get stake member-data))
                                    (updated-proposal
                                        (if (is-eq vote-choice u1)
                                            (merge proposal {yes-votes: (+ (get yes-votes proposal) vote-weight)})
                                            (if (is-eq vote-choice u2)
                                                (merge proposal {no-votes: (+ (get no-votes proposal) vote-weight)})
                                                (merge proposal {abstain-votes: (+ (get abstain-votes proposal) vote-weight)})
                                            )
                                        )
                                    )
                                )
                                
                                (map-set votes {proposal-id: proposal-id, voter: voter} {
                                    vote-weight: vote-weight,
                                    vote-choice: vote-choice,
                                    voted-at: stacks-block-height
                                })
                                
                                (map-set proposals proposal-id updated-proposal)
                                
                                (map-set members voter 
                                    (merge member-data {total-votes-cast: (+ (get total-votes-cast member-data) u1)}))
                                
                                (ok true)
                            )
                        ERR_PROPOSAL_NOT_FOUND
                    )
                )
            ERR_NOT_REGISTERED
        )
    )
)

(define-public (finalize-proposal (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (begin
                (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_VOTING_NOT_ACTIVE)
                (asserts! (> stacks-block-height (get end-block proposal)) ERR_VOTING_NOT_ACTIVE)
                
                (let
                    (
                        (total-votes (+ (+ (get yes-votes proposal) (get no-votes proposal)) (get abstain-votes proposal)))
                        (final-status (calculate-vote-result (get yes-votes proposal) (get no-votes proposal) total-votes))
                    )
                    
                    (map-set proposals proposal-id (merge proposal {status: final-status}))
                    (ok final-status)
                )
            )
        ERR_PROPOSAL_NOT_FOUND
    )
)

(define-public (execute-proposal (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (begin
                (asserts! (is-eq (get status proposal) STATUS_PASSED) ERR_PROPOSAL_NOT_PASSED)
                (asserts! (is-eq (get executed-at proposal) u0) ERR_ALREADY_EXECUTED)
                (asserts! (<= (get amount-requested proposal) (var-get treasury-balance)) ERR_INSUFFICIENT_FUNDS)
                
                (map-set proposals proposal-id 
                    (merge proposal {
                        status: STATUS_EXECUTED,
                        executed-at: stacks-block-height
                    })
                )
                
                (map-set execution-history proposal-id {
                    executed-by: tx-sender,
                    execution-block: stacks-block-height,
                    funds-transferred: (get amount-requested proposal),
                    success: true
                })
                
                (var-set treasury-balance (- (var-get treasury-balance) (get amount-requested proposal)))
                (ok true)
            )
        ERR_PROPOSAL_NOT_FOUND
    )
)

;; ========================================
;; Public Functions - Treasury & Fees
;; ========================================

(define-public (pay-fees (amount uint))
    (begin
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (match (map-get? members tx-sender)
            member-data
                (begin
                    (asserts! (get active member-data) ERR_MEMBER_INACTIVE)
                    
                    (map-set members tx-sender 
                        (merge member-data {
                            fees-paid: (+ (get fees-paid member-data) amount),
                            last-fee-payment: stacks-block-height
                        })
                    )
                    
                    (match (map-get? fee-obligations tx-sender)
                        obligation
                            (map-set fee-obligations tx-sender
                                (merge obligation {
                                    total-paid: (+ (get total-paid obligation) amount),
                                    last-updated: stacks-block-height
                                })
                            )
                        (map-set fee-obligations tx-sender {
                            monthly-amount: u0,
                            total-owed: u0,
                            total-paid: amount,
                            last-updated: stacks-block-height
                        })
                    )
                    
                    (var-set treasury-balance (+ (var-get treasury-balance) amount))
                    (ok true)
                )
            ERR_NOT_REGISTERED
        )
    )
)

(define-public (set-fee-obligation (member principal) (monthly-amount uint))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? members member)) ERR_NOT_REGISTERED)
        
        (match (map-get? fee-obligations member)
            obligation
                (map-set fee-obligations member
                    (merge obligation {
                        monthly-amount: monthly-amount,
                        last-updated: stacks-block-height
                    })
                )
            (map-set fee-obligations member {
                monthly-amount: monthly-amount,
                total-owed: u0,
                total-paid: u0,
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (update-fee-owed (member principal) (additional-owed uint))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        
        (match (map-get? fee-obligations member)
            obligation
                (begin
                    (map-set fee-obligations member
                        (merge obligation {
                            total-owed: (+ (get total-owed obligation) additional-owed),
                            last-updated: stacks-block-height
                        })
                    )
                    (ok true)
                )
            ERR_NOT_REGISTERED
        )
    )
)

;; ========================================
;; Public Functions - Admin
;; ========================================

(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        (var-set admin new-admin)
        (ok true)
    )
)

(define-public (toggle-emergency-mode)
    (begin
        (asserts! (is-eq tx-sender (var-get admin)) ERR_UNAUTHORIZED)
        (var-set emergency-mode (not (var-get emergency-mode)))
        (ok (var-get emergency-mode))
    )
)

;; ========================================
;; Read-Only Functions
;; ========================================

(define-read-only (get-member-info (member principal))
    (map-get? members member)
)

(define-read-only (get-proposal-details (proposal-id uint))
    (map-get? proposals proposal-id)
)

(define-read-only (get-vote-record (proposal-id uint) (voter principal))
    (map-get? votes {proposal-id: proposal-id, voter: voter})
)

(define-read-only (get-treasury-balance)
    (ok (var-get treasury-balance))
)

(define-read-only (get-total-registered-stake)
    (ok (var-get total-registered-stake))
)

(define-read-only (get-quorum-requirement)
    (ok (calculate-quorum (var-get total-registered-stake)))
)

(define-read-only (get-proposal-count)
    (ok (var-get proposal-counter))
)

(define-read-only (check-voting-eligibility (member principal) (proposal-id uint))
    (match (map-get? members member)
        member-data
            (if (get active member-data)
                (if (is-proposal-active proposal-id)
                    (if (is-none (map-get? votes {proposal-id: proposal-id, voter: member}))
                        (ok true)
                        (ok false)
                    )
                    (ok false)
                )
                (ok false)
            )
        (ok false)
    )
)

(define-read-only (get-fee-obligation (member principal))
    (map-get? fee-obligations member)
)

(define-read-only (get-execution-history (proposal-id uint))
    (map-get? execution-history proposal-id)
)

(define-read-only (get-admin)
    (ok (var-get admin))
)

(define-read-only (is-emergency-mode)
    (ok (var-get emergency-mode))
)

(define-read-only (get-member-voting-power (member principal))
    (match (map-get? members member)
        member-data (ok (get stake member-data))
        ERR_NOT_REGISTERED
    )
)

(define-read-only (calculate-member-fee (member principal) (total-amount uint))
    (match (map-get? members member)
        member-data
            (ok (/ (* total-amount (get stake member-data)) MAX_STAKE))
        ERR_NOT_REGISTERED
    )
)

