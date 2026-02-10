;; Public Procurement System - Blockchain-Verified Government Contract Registry
;; A transparent system for recording government procurement, bidding, awards, and spending

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-procurement-not-found (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-bidding-closed (err u104))
(define-constant err-already-awarded (err u105))
(define-constant err-bid-not-found (err u106))
(define-constant err-contract-not-found (err u107))
(define-constant err-milestone-not-found (err u108))
(define-constant err-payment-not-found (err u109))
(define-constant err-invalid-amount (err u110))
(define-constant err-milestone-incomplete (err u111))
(define-constant err-already-completed (err u112))
(define-constant err-invalid-date (err u113))
(define-constant err-budget-exceeded (err u114))

;; Procurement status constants
(define-constant status-open u1)
(define-constant status-bidding u2)
(define-constant status-evaluating u3)
(define-constant status-awarded u4)
(define-constant status-cancelled u5)
(define-constant status-completed u6)

;; Procurement category constants
(define-constant category-infrastructure u1)
(define-constant category-services u2)
(define-constant category-supplies u3)
(define-constant category-equipment u4)
(define-constant category-technology u5)
(define-constant category-professional u6)

;; Data Variables
(define-data-var procurement-nonce uint u0)
(define-data-var bid-nonce uint u0)
(define-data-var contract-nonce uint u0)
(define-data-var milestone-nonce uint u0)
(define-data-var payment-nonce uint u0)
(define-data-var total-procurement-value uint u0)
(define-data-var total-payments-made uint u0)

;; Data Maps

;; Authorization map for procurement officers
(define-map authorized-officers principal bool)

;; Procurement records
(define-map procurements
  { procurement-id: uint }
  {
    title: (string-ascii 256),
    description: (string-utf8 1024),
    department: (string-ascii 128),
    budget: uint,
    category: uint,
    status: uint,
    created-by: principal,
    created-at: uint,
    bidding-deadline: uint,
    evaluation-criteria: (string-utf8 512),
    minimum-requirements: (string-utf8 512),
    urgency-level: uint,
    estimated-duration: uint
  }
)

;; Bid submissions
(define-map bids
  { bid-id: uint }
  {
    procurement-id: uint,
    bidder: principal,
    bidder-name: (string-ascii 128),
    bid-amount: uint,
    proposal-summary: (string-utf8 1024),
    technical-score: uint,
    financial-score: uint,
    submitted-at: uint,
    is-winner: bool,
    compliance-verified: bool,
    evaluation-notes: (string-utf8 512)
  }
)

;; Track bids per procurement
(define-map procurement-bid-count
  { procurement-id: uint }
  { count: uint }
)

;; Awarded contracts
(define-map contracts
  { contract-id: uint }
  {
    procurement-id: uint,
    winning-bid-id: uint,
    contractor: principal,
    contract-value: uint,
    start-date: uint,
    end-date: uint,
    terms: (string-utf8 1024),
    awarded-by: principal,
    awarded-at: uint,
    award-justification: (string-utf8 512),
    performance-bond: uint,
    status: uint,
    completion-percentage: uint
  }
)

;; Project milestones
(define-map milestones
  { milestone-id: uint }
  {
    contract-id: uint,
    description: (string-utf8 512),
    expected-completion: uint,
    actual-completion: uint,
    payment-amount: uint,
    is-completed: bool,
    verified-by: (optional principal),
    verification-notes: (string-utf8 256),
    deliverables: (string-utf8 512)
  }
)

;; Track milestones per contract
(define-map contract-milestone-count
  { contract-id: uint }
  { count: uint }
)

;; Payment records
(define-map payments
  { payment-id: uint }
  {
    contract-id: uint,
    milestone-id: uint,
    amount: uint,
    recipient: principal,
    paid-by: principal,
    paid-at: uint,
    purpose: (string-utf8 512),
    verification-status: bool,
    payment-method: (string-ascii 64),
    invoice-reference: (string-ascii 128)
  }
)

;; Track payments per contract
(define-map contract-payment-total
  { contract-id: uint }
  { total: uint }
)

;; Department spending tracking
(define-map department-spending
  { department: (string-ascii 128) }
  { total-spent: uint, active-contracts: uint }
)

;; Administrative Functions

;; Initialize contract owner as authorized officer
(map-set authorized-officers contract-owner true)

;; Add authorized procurement officer
(define-public (add-officer (officer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-officers officer true))
  )
)

;; Remove procurement officer authorization
(define-public (remove-officer (officer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-officers officer false))
  )
)

;; Check if principal is authorized officer
(define-read-only (is-authorized-officer (officer principal))
  (default-to false (map-get? authorized-officers officer))
)

;; Procurement Management Functions

;; Create new procurement request
(define-public (create-procurement
    (title (string-ascii 256))
    (description (string-utf8 1024))
    (department (string-ascii 128))
    (budget uint)
    (category uint)
    (bidding-deadline uint)
    (evaluation-criteria (string-utf8 512))
    (minimum-requirements (string-utf8 512))
    (urgency-level uint)
    (estimated-duration uint)
  )
  (let
    (
      (procurement-id (+ (var-get procurement-nonce) u1))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (> budget u0) err-invalid-amount)
    (asserts! (> bidding-deadline current-time) err-invalid-date)
    
    (map-set procurements
      { procurement-id: procurement-id }
      {
        title: title,
        description: description,
        department: department,
        budget: budget,
        category: category,
        status: status-bidding,
        created-by: tx-sender,
        created-at: current-time,
        bidding-deadline: bidding-deadline,
        evaluation-criteria: evaluation-criteria,
        minimum-requirements: minimum-requirements,
        urgency-level: urgency-level,
        estimated-duration: estimated-duration
      }
    )
    
    (map-set procurement-bid-count
      { procurement-id: procurement-id }
      { count: u0 }
    )
    
    (var-set procurement-nonce procurement-id)
    (var-set total-procurement-value (+ (var-get total-procurement-value) budget))
    
    (ok procurement-id)
  )
)

;; Submit bid for procurement
(define-public (submit-bid
    (procurement-id uint)
    (bidder-name (string-ascii 128))
    (bid-amount uint)
    (proposal-summary (string-utf8 1024))
  )
  (let
    (
      (bid-id (+ (var-get bid-nonce) u1))
      (procurement (unwrap! (map-get? procurements { procurement-id: procurement-id }) err-procurement-not-found))
      (bid-count-data (unwrap! (map-get? procurement-bid-count { procurement-id: procurement-id }) err-procurement-not-found))
      (current-count (get count bid-count-data))
      (current-time stacks-block-height)
    )
    (asserts! (is-eq (get status procurement) status-bidding) err-bidding-closed)
    (asserts! (< current-time (get bidding-deadline procurement)) err-bidding-closed)
    (asserts! (> bid-amount u0) err-invalid-amount)
    (asserts! (<= bid-amount (get budget procurement)) err-budget-exceeded)
    
    (map-set bids
      { bid-id: bid-id }
      {
        procurement-id: procurement-id,
        bidder: tx-sender,
        bidder-name: bidder-name,
        bid-amount: bid-amount,
        proposal-summary: proposal-summary,
        technical-score: u0,
        financial-score: u0,
        submitted-at: current-time,
        is-winner: false,
        compliance-verified: false,
        evaluation-notes: u""
      }
    )
    
    (map-set procurement-bid-count
      { procurement-id: procurement-id }
      { count: (+ current-count u1) }
    )
    
    (var-set bid-nonce bid-id)
    (ok bid-id)
  )
)

;; Update procurement status
(define-public (update-procurement-status (procurement-id uint) (new-status uint))
  (let
    (
      (procurement (unwrap! (map-get? procurements { procurement-id: procurement-id }) err-procurement-not-found))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (<= new-status status-completed) err-invalid-status)
    
    (map-set procurements
      { procurement-id: procurement-id }
      (merge procurement { status: new-status })
    )
    (ok true)
  )
)

;; Evaluate and score bid
(define-public (evaluate-bid
    (bid-id uint)
    (technical-score uint)
    (financial-score uint)
    (compliance-verified bool)
    (evaluation-notes (string-utf8 512))
  )
  (let
    (
      (bid (unwrap! (map-get? bids { bid-id: bid-id }) err-bid-not-found))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (<= technical-score u100) err-invalid-amount)
    (asserts! (<= financial-score u100) err-invalid-amount)
    
    (map-set bids
      { bid-id: bid-id }
      (merge bid {
        technical-score: technical-score,
        financial-score: financial-score,
        compliance-verified: compliance-verified,
        evaluation-notes: evaluation-notes
      })
    )
    (ok true)
  )
)

;; Award contract to winning bid
(define-public (award-contract
    (procurement-id uint)
    (winning-bid-id uint)
    (start-date uint)
    (end-date uint)
    (terms (string-utf8 1024))
    (award-justification (string-utf8 512))
    (performance-bond uint)
  )
  (let
    (
      (contract-id (+ (var-get contract-nonce) u1))
      (procurement (unwrap! (map-get? procurements { procurement-id: procurement-id }) err-procurement-not-found))
      (winning-bid (unwrap! (map-get? bids { bid-id: winning-bid-id }) err-bid-not-found))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (is-eq (get procurement-id winning-bid) procurement-id) err-bid-not-found)
    (asserts! (is-eq (get status procurement) status-evaluating) err-invalid-status)
    (asserts! (> end-date start-date) err-invalid-date)
    
    (map-set contracts
      { contract-id: contract-id }
      {
        procurement-id: procurement-id,
        winning-bid-id: winning-bid-id,
        contractor: (get bidder winning-bid),
        contract-value: (get bid-amount winning-bid),
        start-date: start-date,
        end-date: end-date,
        terms: terms,
        awarded-by: tx-sender,
        awarded-at: current-time,
        award-justification: award-justification,
        performance-bond: performance-bond,
        status: status-awarded,
        completion-percentage: u0
      }
    )
    
    (map-set bids
      { bid-id: winning-bid-id }
      (merge winning-bid { is-winner: true })
    )
    
    (map-set procurements
      { procurement-id: procurement-id }
      (merge procurement { status: status-awarded })
    )
    
    (map-set contract-milestone-count
      { contract-id: contract-id }
      { count: u0 }
    )
    
    (map-set contract-payment-total
      { contract-id: contract-id }
      { total: u0 }
    )
    
    (var-set contract-nonce contract-id)
    (ok contract-id)
  )
)

;; Milestone and Payment Functions

;; Create milestone for contract
(define-public (create-milestone
    (contract-id uint)
    (description (string-utf8 512))
    (expected-completion uint)
    (payment-amount uint)
    (deliverables (string-utf8 512))
  )
  (let
    (
      (milestone-id (+ (var-get milestone-nonce) u1))
      (contract-data (unwrap! (map-get? contracts { contract-id: contract-id }) err-contract-not-found))
      (milestone-count-data (unwrap! (map-get? contract-milestone-count { contract-id: contract-id }) err-contract-not-found))
      (current-count (get count milestone-count-data))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (> payment-amount u0) err-invalid-amount)
    (asserts! (> expected-completion stacks-block-height) err-invalid-date)
    
    (map-set milestones
      { milestone-id: milestone-id }
      {
        contract-id: contract-id,
        description: description,
        expected-completion: expected-completion,
        actual-completion: u0,
        payment-amount: payment-amount,
        is-completed: false,
        verified-by: none,
        verification-notes: u"",
        deliverables: deliverables
      }
    )
    
    (map-set contract-milestone-count
      { contract-id: contract-id }
      { count: (+ current-count u1) }
    )
    
    (var-set milestone-nonce milestone-id)
    (ok milestone-id)
  )
)

;; Mark milestone as completed
(define-public (complete-milestone
    (milestone-id uint)
    (verification-notes (string-utf8 256))
  )
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-milestone-not-found))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (not (get is-completed milestone)) err-already-completed)
    
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        is-completed: true,
        actual-completion: current-time,
        verified-by: (some tx-sender),
        verification-notes: verification-notes
      })
    )
    (ok true)
  )
)

;; Process payment for completed milestone
(define-public (process-payment
    (contract-id uint)
    (milestone-id uint)
    (payment-method (string-ascii 64))
    (invoice-reference (string-ascii 128))
  )
  (let
    (
      (payment-id (+ (var-get payment-nonce) u1))
      (contract-data (unwrap! (map-get? contracts { contract-id: contract-id }) err-contract-not-found))
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-milestone-not-found))
      (payment-total-data (unwrap! (map-get? contract-payment-total { contract-id: contract-id }) err-contract-not-found))
      (current-total (get total payment-total-data))
      (payment-amount (get payment-amount milestone))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (is-eq (get contract-id milestone) contract-id) err-milestone-not-found)
    (asserts! (get is-completed milestone) err-milestone-incomplete)
    (asserts! (<= (+ current-total payment-amount) (get contract-value contract-data)) err-budget-exceeded)
    
    (map-set payments
      { payment-id: payment-id }
      {
        contract-id: contract-id,
        milestone-id: milestone-id,
        amount: payment-amount,
        recipient: (get contractor contract-data),
        paid-by: tx-sender,
        paid-at: current-time,
        purpose: (get description milestone),
        verification-status: true,
        payment-method: payment-method,
        invoice-reference: invoice-reference
      }
    )
    
    (map-set contract-payment-total
      { contract-id: contract-id }
      { total: (+ current-total payment-amount) }
    )
    
    (var-set payment-nonce payment-id)
    (var-set total-payments-made (+ (var-get total-payments-made) payment-amount))
    
    (ok payment-id)
  )
)

;; Update contract completion percentage
(define-public (update-contract-progress (contract-id uint) (completion-percentage uint))
  (let
    (
      (contract-data (unwrap! (map-get? contracts { contract-id: contract-id }) err-contract-not-found))
    )
    (asserts! (is-authorized-officer tx-sender) err-not-authorized)
    (asserts! (<= completion-percentage u100) err-invalid-amount)
    
    (map-set contracts
      { contract-id: contract-id }
      (merge contract-data { completion-percentage: completion-percentage })
    )
    (ok true)
  )
)

;; Read-only Functions for Transparency and Auditing

;; Get procurement details
(define-read-only (get-procurement (procurement-id uint))
  (map-get? procurements { procurement-id: procurement-id })
)

;; Get bid details
(define-read-only (get-bid (bid-id uint))
  (map-get? bids { bid-id: bid-id })
)

;; Get contract details
(define-read-only (get-contract (contract-id uint))
  (map-get? contracts { contract-id: contract-id })
)

;; Get milestone details
(define-read-only (get-milestone (milestone-id uint))
  (map-get? milestones { milestone-id: milestone-id })
)

;; Get payment details
(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

;; Get total number of bids for procurement
(define-read-only (get-procurement-bid-count (procurement-id uint))
  (default-to { count: u0 } (map-get? procurement-bid-count { procurement-id: procurement-id }))
)

;; Get total milestones for contract
(define-read-only (get-contract-milestone-count (contract-id uint))
  (default-to { count: u0 } (map-get? contract-milestone-count { contract-id: contract-id }))
)

;; Get total payments for contract
(define-read-only (get-contract-payment-total (contract-id uint))
  (default-to { total: u0 } (map-get? contract-payment-total { contract-id: contract-id }))
)

;; Get department spending
(define-read-only (get-department-spending (department (string-ascii 128)))
  (default-to { total-spent: u0, active-contracts: u0 } (map-get? department-spending { department: department }))
)

;; Get current procurement nonce (total procurements created)
(define-read-only (get-total-procurements)
  (var-get procurement-nonce)
)

;; Get current bid nonce (total bids submitted)
(define-read-only (get-total-bids)
  (var-get bid-nonce)
)

;; Get current contract nonce (total contracts awarded)
(define-read-only (get-total-contracts)
  (var-get contract-nonce)
)

;; Get total procurement value
(define-read-only (get-total-procurement-value)
  (var-get total-procurement-value)
)

;; Get total payments made
(define-read-only (get-total-payments-made)
  (var-get total-payments-made)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

;; title: procurement-registry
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

