;; Venturo Smart Contract
;; A decentralized platform for pooling investments in startup ventures

;; Constants
(define-constant platform-admin tx-sender)
(define-constant err-admin-required (err u100))
(define-constant err-venture-missing (err u101))
(define-constant err-access-denied (err u102))
(define-constant err-invalid-value (err u103))
(define-constant err-venture-inactive (err u104))
(define-constant err-goal-not-met (err u105))
(define-constant err-duplicate-investment (err u106))
(define-constant err-funds-unavailable (err u107))
(define-constant err-time-expired (err u108))
(define-constant err-time-remaining (err u109))
(define-constant err-invalid-timeframe (err u110))

;; Data Variables
(define-data-var venture-counter uint u1)
(define-data-var commission-rate uint u250) ;; 2.5% commission (250 basis points)

;; Data Maps
(define-map ventures
  uint
  {
    founder: principal,
    venture-name: (string-ascii 100),
    pitch: (string-ascii 500),
    funding-goal: uint,
    raised-amount: uint,
    close-date: uint,
    active-status: bool,
    fully-funded: bool,
    recipient: principal
  }
)

(define-map investments
  {venture-id: uint, investor: principal}
  {invested: uint, block-height: uint}
)

(define-map investor-totals
  {venture-id: uint, investor: principal}
  uint
)

(define-map venture-investors
  uint
  (list 100 principal)
)

;; Read-only functions
(define-read-only (get-venture (venture-id uint))
  (map-get? ventures venture-id)
)

(define-read-only (get-investment (venture-id uint) (investor principal))
  (map-get? investments {venture-id: venture-id, investor: investor})
)

(define-read-only (get-investor-total (venture-id uint) (investor principal))
  (default-to u0 (map-get? investor-totals {venture-id: venture-id, investor: investor}))
)

(define-read-only (get-venture-investors (venture-id uint))
  (default-to (list) (map-get? venture-investors venture-id))
)

(define-read-only (get-venture-counter)
  (var-get venture-counter)
)

(define-read-only (get-commission-rate)
  (var-get commission-rate)
)

(define-read-only (has-venture-expired (venture-id uint))
  (match (get-venture venture-id)
    venture-info (> stacks-block-height (get close-date venture-info))
    true
  )
)

(define-read-only (compute-commission (amount uint))
  (/ (* amount (var-get commission-rate)) u10000)
)

;; Private functions
(define-private (register-investor (venture-id uint) (investor principal))
  (let (
    (existing-investors (get-venture-investors venture-id))
  )
    (if (is-none (index-of existing-investors investor))
      (begin
        (map-set venture-investors venture-id (unwrap! (as-max-len? (append existing-investors investor) u100) (err u999)))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Public functions
(define-public (launch-venture (venture-name (string-ascii 100)) (pitch (string-ascii 500)) (funding-goal uint) (close-date uint) (recipient principal))
  (let (
    (venture-id (var-get venture-counter))
  )
    (asserts! (> funding-goal u0) err-invalid-value)
    (asserts! (> close-date stacks-block-height) err-invalid-timeframe)
    
    (map-set ventures venture-id {
      founder: tx-sender,
      venture-name: venture-name,
      pitch: pitch,
      funding-goal: funding-goal,
      raised-amount: u0,
      close-date: close-date,
      active-status: true,
      fully-funded: false,
      recipient: recipient
    })
    
    (var-set venture-counter (+ venture-id u1))
    (ok venture-id)
  )
)

(define-public (invest-in-venture (venture-id uint) (amount uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
    (existing-investment (get-investor-total venture-id tx-sender))
  )
    (asserts! (> amount u0) err-invalid-value)
    (asserts! (get active-status venture-info) err-venture-inactive)
    (asserts! (not (has-venture-expired venture-id)) err-time-expired)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set investments {venture-id: venture-id, investor: tx-sender} {
      invested: amount,
      block-height: stacks-block-height
    })
    
    (map-set investor-totals {venture-id: venture-id, investor: tx-sender} (+ existing-investment amount))
    
    (try! (register-investor venture-id tx-sender))
    
    (map-set ventures venture-id (merge venture-info {
      raised-amount: (+ (get raised-amount venture-info) amount)
    }))
    
    (ok true)
  )
)

(define-public (close-venture (venture-id uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
    (commission-amount (compute-commission (get raised-amount venture-info)))
    (payout-amount (- (get raised-amount venture-info) commission-amount))
  )
    (asserts! (or (is-eq tx-sender (get founder venture-info)) (is-eq tx-sender platform-admin)) err-access-denied)
    (asserts! (get active-status venture-info) err-venture-inactive)
    (asserts! (>= (get raised-amount venture-info) (get funding-goal venture-info)) err-goal-not-met)
    
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get recipient venture-info))))
    (try! (as-contract (stx-transfer? commission-amount tx-sender platform-admin)))
    
    (map-set ventures venture-id (merge venture-info {
      active-status: false,
      fully-funded: true
    }))
    
    (ok true)
  )
)

(define-public (abort-venture (venture-id uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
  )
    (asserts! (or (is-eq tx-sender (get founder venture-info)) (is-eq tx-sender platform-admin)) err-access-denied)
    (asserts! (get active-status venture-info) err-venture-inactive)
    (asserts! (not (get fully-funded venture-info)) err-venture-inactive)
    
    (map-set ventures venture-id (merge venture-info {
      active-status: false
    }))
    
    (ok true)
  )
)

(define-public (process-refunds (venture-id uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
    (investors (get-venture-investors venture-id))
  )
    (asserts! (or (is-eq tx-sender (get founder venture-info)) (is-eq tx-sender platform-admin)) err-access-denied)
    (asserts! (not (get active-status venture-info)) err-venture-inactive)
    (asserts! (not (get fully-funded venture-info)) err-venture-inactive)
    (asserts! (or (has-venture-expired venture-id) (< (get raised-amount venture-info) (get funding-goal venture-info))) err-time-remaining)
    
    (fold process-investor-refund investors (ok true))
  )
)

(define-private (process-investor-refund (investor principal) (prior-result (response bool uint)))
  (match prior-result
    success (let (
      (venture-id (var-get venture-counter))
      (refund-amount (get-investor-total venture-id investor))
    )
      (if (> refund-amount u0)
        (begin
          (try! (as-contract (stx-transfer? refund-amount tx-sender investor)))
          (map-delete investor-totals {venture-id: venture-id, investor: investor})
          (ok true)
        )
        (ok true)
      )
    )
    error (err error)
  )
)

(define-public (claim-refund (venture-id uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
    (refund-amount (get-investor-total venture-id tx-sender))
  )
    (asserts! (> refund-amount u0) err-venture-missing)
    (asserts! (not (get active-status venture-info)) err-venture-inactive)
    (asserts! (not (get fully-funded venture-info)) err-venture-inactive)
    
    (try! (as-contract (stx-transfer? refund-amount tx-sender tx-sender)))
    
    (map-delete investor-totals {venture-id: venture-id, investor: tx-sender})
    
    (ok true)
  )
)

;; Admin functions
(define-public (update-commission-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender platform-admin) err-admin-required)
    (asserts! (<= new-rate u1000) err-invalid-value)
    (var-set commission-rate new-rate)
    (ok true)
  )
)

(define-public (emergency-halt-venture (venture-id uint))
  (let (
    (venture-info (unwrap! (get-venture venture-id) err-venture-missing))
  )
    (asserts! (is-eq tx-sender platform-admin) err-admin-required)
    
    (map-set ventures venture-id (merge venture-info {
      active-status: false
    }))
    
    (ok true)
  )
)