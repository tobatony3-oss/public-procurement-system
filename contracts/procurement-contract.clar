;; Public Procurement System - Blockchain-Verified Government Contract Management
;; A transparent system for managing government procurement, bidding, awards, and payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-not-found (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-deadline-passed (err u106))
(define-constant err-already-awarded (err u107))
(define-constant err-no-bids (err u108))
(define-constant err-invalid-bid (err u109))
(define-constant err-budget-exceeded (err u110))
(define-constant err-vendor-blacklisted (err u111))
(define-constant err-milestone-incomplete (err u112))
(define-constant err-payment-already-made (err u113))
(define-constant err-invalid-score (err u114))

;; Status codes
(define-constant status-open u1)
(define-constant status-evaluation u2)
(define-constant status-awarded u3)
(define-constant status-in-progress u4)
(define-constant status-completed u5)
(define-constant status-cancelled u6)

;; Bid status codes
(define-constant bid-submitted u1)
(define-constant bid-under-review u2)
(define-constant bid-accepted u3)
(define-constant bid-rejected u4)

;; Data Variables
(define-data-var contract-counter uint u0)
(define-data-var bid-counter uint u0)
(define-data-var payment-counter uint u0)
(define-data-var milestone-counter uint u0)
(define-data-var vendor-counter uint u0)

;; Data Maps

;; Authorized procurement officers
(define-map authorized-officers principal bool)

;; Vendor registry with reputation scores
(define-map vendors
  principal
  {
    name: (string-ascii 100),
    registration-date: uint,
    completed-contracts: uint,
    reputation-score: uint,
    is-blacklisted: bool,
    total-value-delivered: uint
  }
)

;; Procurement contracts
(define-map procurement-contracts
  uint
  {
    title: (string-ascii 200),
    description: (string-ascii 500),
    issuing-agency: principal,
    budget: uint,
    category: (string-ascii 50),
    deadline: uint,
    status: uint,
    created-at: uint,
    bid-count: uint,
    minimum-qualification-score: uint
  }
)

;; Bids submitted for procurement contracts
(define-map bids
  uint
  {
    contract-id: uint,
    bidder: principal,
    bid-amount: uint,
    proposal: (string-ascii 500),
    delivery-timeline: uint,
    submitted-at: uint,
    status: uint,
    evaluation-notes: (string-ascii 300)
  }
)

;; Contract awards
(define-map contract-awards
  uint
  {
    bid-id: uint,
    awarded-to: principal,
    award-amount: uint,
    award-date: uint,
    justification: (string-ascii 500),
    contract-start-date: uint,
    contract-end-date: uint,
    total-milestones: uint
  }
)

;; Payment milestones
(define-map milestones
  uint
  {
    contract-id: uint,
    milestone-number: uint,
    description: (string-ascii 200),
    expected-completion: uint,
    milestone-amount: uint,
    is-completed: bool,
    completion-date: uint,
    verified-by: (optional principal)
  }
)

;; Payment records
(define-map payments
  uint
  {
    contract-id: uint,
    milestone-id: uint,
    recipient: principal,
    amount: uint,
    payment-date: uint,
    authorized-by: principal,
    transaction-reference: (string-ascii 100)
  }
)

;; Bid tracking per contract
(define-map contract-bids
  { contract-id: uint, bid-index: uint }
  uint
)

;; Milestone tracking per contract
(define-map contract-milestones
  { contract-id: uint, milestone-index: uint }
  uint
)

;; Private Functions

(define-private (is-authorized-officer (account principal))
  (default-to false (map-get? authorized-officers account))
)

(define-private (is-vendor-registered (vendor principal))
  (is-some (map-get? vendors vendor))
)

(define-private (is-vendor-blacklisted (vendor principal))
  (match (map-get? vendors vendor)
    vendor-data (get is-blacklisted vendor-data)
    false
  )
)

(define-private (get-vendor-score (vendor principal))
  (match (map-get? vendors vendor)
    vendor-data (get reputation-score vendor-data)
    u0
  )
)

;; Public Functions - Administrative

(define-public (add-authorized-officer (officer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-officers officer true))
  )
)

(define-public (remove-authorized-officer (officer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-officers officer))
  )
)

;; Vendor Management

(define-public (register-vendor (name (string-ascii 100)))
  (let
    (
      (vendor tx-sender)
    )
    (asserts! (not (is-vendor-registered vendor)) err-already-exists)
    (map-set vendors vendor {
      name: name,
      registration-date: stacks-block-height,
      completed-contracts: u0,
      reputation-score: u50,
      is-blacklisted: false,
      total-value-delivered: u0
    })
    (var-set vendor-counter (+ (var-get vendor-counter) u1))
    (ok true)
  )
)

(define-public (update-vendor-score (vendor principal) (new-score uint))
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (is-vendor-registered vendor) err-not-found)
    (asserts! (<= new-score u100) err-invalid-score)
    (match (map-get? vendors vendor)
      vendor-data
        (ok (map-set vendors vendor (merge vendor-data { reputation-score: new-score })))
      err-not-found
    )
  )
)

(define-public (blacklist-vendor (vendor principal) (blacklist bool))
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (is-vendor-registered vendor) err-not-found)
    (match (map-get? vendors vendor)
      vendor-data
        (ok (map-set vendors vendor (merge vendor-data { is-blacklisted: blacklist })))
      err-not-found
    )
  )
)

;; Procurement Contract Management

(define-public (publish-procurement-contract
    (title (string-ascii 200))
    (description (string-ascii 500))
    (budget uint)
    (category (string-ascii 50))
    (deadline uint)
    (min-qualification-score uint)
  )
  (let
    (
      (contract-id (+ (var-get contract-counter) u1))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (> budget u0) err-invalid-amount)
    (asserts! (> deadline stacks-block-height) err-deadline-passed)
    (asserts! (<= min-qualification-score u100) err-invalid-score)
    
    (map-set procurement-contracts contract-id {
      title: title,
      description: description,
      issuing-agency: tx-sender,
      budget: budget,
      category: category,
      deadline: deadline,
      status: status-open,
      created-at: stacks-block-height,
      bid-count: u0,
      minimum-qualification-score: min-qualification-score
    })
    
    (var-set contract-counter contract-id)
    (ok contract-id)
  )
)

(define-public (update-contract-status (contract-id uint) (new-status uint))
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (match (map-get? procurement-contracts contract-id)
      contract-data
        (begin
          (asserts! (<= new-status status-cancelled) err-invalid-status)
          (ok (map-set procurement-contracts contract-id (merge contract-data { status: new-status })))
        )
      err-not-found
    )
  )
)

;; Bidding Functions

(define-public (submit-bid
    (contract-id uint)
    (bid-amount uint)
    (proposal (string-ascii 500))
    (delivery-timeline uint)
  )
  (let
    (
      (bid-id (+ (var-get bid-counter) u1))
      (bidder tx-sender)
    )
    (asserts! (is-vendor-registered bidder) err-not-authorized)
    (asserts! (not (is-vendor-blacklisted bidder)) err-vendor-blacklisted)
    
    (match (map-get? procurement-contracts contract-id)
      contract-data
        (begin
          (asserts! (is-eq (get status contract-data) status-open) err-invalid-status)
          (asserts! (< stacks-block-height (get deadline contract-data)) err-deadline-passed)
          (asserts! (<= bid-amount (get budget contract-data)) err-budget-exceeded)
          (asserts! (>= (get-vendor-score bidder) (get minimum-qualification-score contract-data)) err-invalid-bid)
          
          (map-set bids bid-id {
            contract-id: contract-id,
            bidder: bidder,
            bid-amount: bid-amount,
            proposal: proposal,
            delivery-timeline: delivery-timeline,
            submitted-at: stacks-block-height,
            status: bid-submitted,
            evaluation-notes: ""
          })
          
          (map-set contract-bids { contract-id: contract-id, bid-index: (get bid-count contract-data) } bid-id)
          (map-set procurement-contracts contract-id (merge contract-data { bid-count: (+ (get bid-count contract-data) u1) }))
          
          (var-set bid-counter bid-id)
          (ok bid-id)
        )
      err-not-found
    )
  )
)

(define-public (update-bid-status
    (bid-id uint)
    (new-status uint)
    (evaluation-notes (string-ascii 300))
  )
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (match (map-get? bids bid-id)
      bid-data
        (begin
          (asserts! (<= new-status bid-rejected) err-invalid-status)
          (ok (map-set bids bid-id (merge bid-data {
            status: new-status,
            evaluation-notes: evaluation-notes
          })))
        )
      err-not-found
    )
  )
)

;; Contract Award Functions

(define-public (award-contract
    (contract-id uint)
    (winning-bid-id uint)
    (justification (string-ascii 500))
    (contract-start uint)
    (contract-end uint)
    (total-milestones uint)
  )
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    
    (match (map-get? procurement-contracts contract-id)
      contract-data
        (begin
          (asserts! (or (is-eq (get status contract-data) status-open) 
                       (is-eq (get status contract-data) status-evaluation)) err-invalid-status)
          (asserts! (> (get bid-count contract-data) u0) err-no-bids)
          
          (match (map-get? bids winning-bid-id)
            bid-data
              (begin
                (asserts! (is-eq (get contract-id bid-data) contract-id) err-invalid-bid)
                (asserts! (is-eq (get status bid-data) bid-submitted) err-invalid-bid)
                
                (map-set contract-awards contract-id {
                  bid-id: winning-bid-id,
                  awarded-to: (get bidder bid-data),
                  award-amount: (get bid-amount bid-data),
                  award-date: stacks-block-height,
                  justification: justification,
                  contract-start-date: contract-start,
                  contract-end-date: contract-end,
                  total-milestones: total-milestones
                })
                
                (map-set bids winning-bid-id (merge bid-data { status: bid-accepted }))
                (map-set procurement-contracts contract-id (merge contract-data { status: status-awarded }))
                
                (ok true)
              )
            err-not-found
          )
        )
      err-not-found
    )
  )
)

;; Milestone Management

(define-public (create-milestone
    (contract-id uint)
    (milestone-number uint)
    (description (string-ascii 200))
    (expected-completion uint)
    (milestone-amount uint)
  )
  (let
    (
      (milestone-id (+ (var-get milestone-counter) u1))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    
    (match (map-get? procurement-contracts contract-id)
      contract-data
        (begin
          (asserts! (is-eq (get status contract-data) status-awarded) err-invalid-status)
          
          (map-set milestones milestone-id {
            contract-id: contract-id,
            milestone-number: milestone-number,
            description: description,
            expected-completion: expected-completion,
            milestone-amount: milestone-amount,
            is-completed: false,
            completion-date: u0,
            verified-by: none
          })
          
          (map-set contract-milestones 
            { contract-id: contract-id, milestone-index: (- milestone-number u1) } 
            milestone-id
          )
          
          (var-set milestone-counter milestone-id)
          (ok milestone-id)
        )
      err-not-found
    )
  )
)

(define-public (complete-milestone (milestone-id uint))
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    
    (match (map-get? milestones milestone-id)
      milestone-data
        (begin
          (asserts! (not (get is-completed milestone-data)) err-invalid-status)
          
          (ok (map-set milestones milestone-id (merge milestone-data {
            is-completed: true,
            completion-date: stacks-block-height,
            verified-by: (some tx-sender)
          })))
        )
      err-not-found
    )
  )
)

;; Payment Processing

(define-public (process-payment
    (contract-id uint)
    (milestone-id uint)
    (transaction-ref (string-ascii 100))
  )
  (let
    (
      (payment-id (+ (var-get payment-counter) u1))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    
    (match (map-get? milestones milestone-id)
      milestone-data
        (begin
          (asserts! (is-eq (get contract-id milestone-data) contract-id) err-not-found)
          (asserts! (get is-completed milestone-data) err-milestone-incomplete)
          
          (match (map-get? contract-awards contract-id)
            award-data
              (begin
                (map-set payments payment-id {
                  contract-id: contract-id,
                  milestone-id: milestone-id,
                  recipient: (get awarded-to award-data),
                  amount: (get milestone-amount milestone-data),
                  payment-date: stacks-block-height,
                  authorized-by: tx-sender,
                  transaction-reference: transaction-ref
                })
                
                (var-set payment-counter payment-id)
                
                (match (map-get? vendors (get awarded-to award-data))
                  vendor-data
                    (map-set vendors (get awarded-to award-data) (merge vendor-data {
                      total-value-delivered: (+ (get total-value-delivered vendor-data) (get milestone-amount milestone-data))
                    }))
                  true
                )
                
                (ok payment-id)
              )
            err-not-found
          )
        )
      err-not-found
    )
  )
)

(define-public (complete-contract (contract-id uint))
  (begin
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    
    (match (map-get? procurement-contracts contract-id)
      contract-data
        (begin
          (match (map-get? contract-awards contract-id)
            award-data
              (begin
                (map-set procurement-contracts contract-id (merge contract-data { status: status-completed }))
                
                (match (map-get? vendors (get awarded-to award-data))
                  vendor-data
                    (map-set vendors (get awarded-to award-data) (merge vendor-data {
                      completed-contracts: (+ (get completed-contracts vendor-data) u1)
                    }))
                  true
                )
                
                (ok true)
              )
            err-not-found
          )
        )
      err-not-found
    )
  )
)

;; Read-only Functions

(define-read-only (get-contract-details (contract-id uint))
  (map-get? procurement-contracts contract-id)
)

(define-read-only (get-bid-details (bid-id uint))
  (map-get? bids bid-id)
)

(define-read-only (get-contract-award (contract-id uint))
  (map-get? contract-awards contract-id)
)

(define-read-only (get-milestone-details (milestone-id uint))
  (map-get? milestones milestone-id)
)

(define-read-only (get-payment-details (payment-id uint))
  (map-get? payments payment-id)
)

(define-read-only (get-vendor-details (vendor principal))
  (map-get? vendors vendor)
)

(define-read-only (get-contract-bid (contract-id uint) (bid-index uint))
  (map-get? contract-bids { contract-id: contract-id, bid-index: bid-index })
)

(define-read-only (get-contract-milestone (contract-id uint) (milestone-index uint))
  (map-get? contract-milestones { contract-id: contract-id, milestone-index: milestone-index })
)

(define-read-only (is-officer-authorized (officer principal))
  (is-authorized-officer officer)
)

(define-read-only (get-total-contracts)
  (var-get contract-counter)
)

(define-read-only (get-total-bids)
  (var-get bid-counter)
)

(define-read-only (get-total-payments)
  (var-get payment-counter)
)

(define-read-only (get-total-vendors)
  (var-get vendor-counter)
)

;; title: procurement-contract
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

