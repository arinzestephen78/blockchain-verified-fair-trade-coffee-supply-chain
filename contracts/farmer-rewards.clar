;; Farmer Rewards Smart Contract
;; Manages fair trade premiums and direct farmer compensation

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-FARMER-NOT-FOUND (err u401))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-INVALID-AMOUNT (err u403))
(define-constant ERR-REWARD-NOT-FOUND (err u404))
(define-constant ERR-ALREADY-CLAIMED (err u405))
(define-constant ERR-INVALID-BATCH (err u406))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant BASE-PREMIUM-RATE u10) ;; 10 microSTX per kg
(define-constant QUALITY-MULTIPLIER u5) ;; Additional 5 microSTX per quality point
(define-constant CERTIFICATION-BONUS u50) ;; 50 microSTX bonus for certifications
(define-constant MAX-REWARD-POOL u10000000000) ;; 10,000 STX max pool

;; Data variables
(define-data-var reward-pool uint u0)
(define-data-var total-distributed uint u0)
(define-data-var reward-counter uint u0)
(define-data-var contract-paused bool false)

;; Farmer reward tracking
(define-map farmer-rewards principal {
  total-earned: uint,
  total-claimed: uint,
  pending-rewards: uint,
  last-reward-date: uint,
  batches-rewarded: uint,
  quality-bonus-earned: uint
})

;; Individual reward records
(define-map reward-records uint {
  farmer: principal,
  batch-id: (buff 32),
  base-reward: uint,
  quality-bonus: uint,
  certification-bonus: uint,
  total-reward: uint,
  date-created: uint,
  date-claimed: (optional uint),
  is-claimed: bool
})

;; Batch reward eligibility
(define-map batch-rewards (buff 32) {
  farmer: principal,
  quantity-kg: uint,
  quality-score: uint,
  certifications: (list 5 (string-ascii 50)),
  reward-calculated: bool,
  reward-id: (optional uint)
})

;; Premium contributors (buyers/importers who fund the reward pool)
(define-map premium-contributors principal {
  total-contributed: uint,
  contribution-count: uint,
  last-contribution: uint,
  is-active: bool
})

;; Authorized reward administrators
(define-map reward-admins principal bool)

;; Initialize contract owner as admin
(map-set reward-admins CONTRACT-OWNER true)

;; Public functions

;; Contribute to the reward pool
(define-public (contribute-to-pool (amount uint))
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (contributor-info (default-to {total-contributed: u0, contribution-count: u0, last-contribution: u0, is-active: false} (map-get? premium-contributors tx-sender)))
    (current-pool (var-get reward-pool))
  )
    ;; Validate amount
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= (+ current-pool amount) MAX-REWARD-POOL) ERR-INVALID-AMOUNT)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update reward pool
    (var-set reward-pool (+ current-pool amount))
    
    ;; Update contributor record
    (map-set premium-contributors tx-sender {
      total-contributed: (+ (get total-contributed contributor-info) amount),
      contribution-count: (+ (get contribution-count contributor-info) u1),
      last-contribution: current-time,
      is-active: true
    })
    
    (ok amount)
  )
)

;; Calculate reward for a coffee batch
(define-public (calculate-batch-reward
    (batch-id (buff 32))
    (farmer principal)
    (quantity-kg uint)
    (quality-score uint)
    (certifications (list 5 (string-ascii 50)))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (reward-id (var-get reward-counter))
    (base-reward (* quantity-kg BASE-PREMIUM-RATE))
    (quality-bonus (* quality-score QUALITY-MULTIPLIER))
    (cert-bonus (* (len certifications) CERTIFICATION-BONUS))
    (total-reward (+ base-reward quality-bonus cert-bonus))
    (farmer-info (default-to {total-earned: u0, total-claimed: u0, pending-rewards: u0, last-reward-date: u0, batches-rewarded: u0, quality-bonus-earned: u0} (map-get? farmer-rewards farmer)))
  )
    ;; Validate inputs
    (asserts! (default-to false (map-get? reward-admins tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> quantity-kg u0) ERR-INVALID-AMOUNT)
    (asserts! (<= quality-score u100) ERR-INVALID-AMOUNT)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Check if batch already has reward calculated
    (asserts! (is-none (map-get? batch-rewards batch-id)) ERR-INVALID-BATCH)
    
    ;; Ensure sufficient funds in pool
    (asserts! (>= (var-get reward-pool) total-reward) ERR-INSUFFICIENT-FUNDS)
    
    ;; Create reward record
    (map-set reward-records reward-id {
      farmer: farmer,
      batch-id: batch-id,
      base-reward: base-reward,
      quality-bonus: quality-bonus,
      certification-bonus: cert-bonus,
      total-reward: total-reward,
      date-created: current-time,
      date-claimed: none,
      is-claimed: false
    })
    
    ;; Record batch reward info
    (map-set batch-rewards batch-id {
      farmer: farmer,
      quantity-kg: quantity-kg,
      quality-score: quality-score,
      certifications: certifications,
      reward-calculated: true,
      reward-id: (some reward-id)
    })
    
    ;; Update farmer rewards
    (map-set farmer-rewards farmer {
      total-earned: (+ (get total-earned farmer-info) total-reward),
      total-claimed: (get total-claimed farmer-info),
      pending-rewards: (+ (get pending-rewards farmer-info) total-reward),
      last-reward-date: current-time,
      batches-rewarded: (+ (get batches-rewarded farmer-info) u1),
      quality-bonus-earned: (+ (get quality-bonus-earned farmer-info) quality-bonus)
    })
    
    ;; Update global counters
    (var-set reward-counter (+ reward-id u1))
    
    (ok reward-id)
  )
)

;; Claim pending rewards
(define-public (claim-rewards (reward-id uint))
  (let (
    (reward-info (unwrap! (map-get? reward-records reward-id) ERR-REWARD-NOT-FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (farmer-info (unwrap! (map-get? farmer-rewards (get farmer reward-info)) ERR-FARMER-NOT-FOUND))
    (reward-amount (get total-reward reward-info))
  )
    ;; Validate claim
    (asserts! (is-eq tx-sender (get farmer reward-info)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-claimed reward-info)) ERR-ALREADY-CLAIMED)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Ensure sufficient funds
    (asserts! (>= (var-get reward-pool) reward-amount) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer reward to farmer
    (try! (as-contract (stx-transfer? reward-amount tx-sender (get farmer reward-info))))
    
    ;; Update reward record as claimed
    (map-set reward-records reward-id {
      farmer: (get farmer reward-info),
      batch-id: (get batch-id reward-info),
      base-reward: (get base-reward reward-info),
      quality-bonus: (get quality-bonus reward-info),
      certification-bonus: (get certification-bonus reward-info),
      total-reward: (get total-reward reward-info),
      date-created: (get date-created reward-info),
      date-claimed: (some current-time),
      is-claimed: true
    })
    
    ;; Update farmer totals
    (map-set farmer-rewards (get farmer reward-info) {
      total-earned: (get total-earned farmer-info),
      total-claimed: (+ (get total-claimed farmer-info) reward-amount),
      pending-rewards: (- (get pending-rewards farmer-info) reward-amount),
      last-reward-date: (get last-reward-date farmer-info),
      batches-rewarded: (get batches-rewarded farmer-info),
      quality-bonus-earned: (get quality-bonus-earned farmer-info)
    })
    
    ;; Update global tracking
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    (var-set total-distributed (+ (var-get total-distributed) reward-amount))
    
    (ok reward-amount)
  )
)

;; Bulk reward distribution for multiple batches
(define-public (distribute-bulk-rewards (reward-ids (list 10 uint)))
  (let (
    (results (map claim-single-reward reward-ids))
  )
    (asserts! (default-to false (map-get? reward-admins tx-sender)) ERR-NOT-AUTHORIZED)
    (ok results)
  )
)

;; Admin functions

;; Add reward administrator
(define-public (add-reward-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set reward-admins admin true)
    (ok true)
  )
)

;; Remove reward administrator
(define-public (remove-reward-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set reward-admins admin false)
    (ok true)
  )
)

;; Emergency pause/unpause
(define-public (set-contract-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused paused)
    (ok paused)
  )
)

;; Emergency withdraw (admin only)
(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get reward-pool)) ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER)))
    (var-set reward-pool (- (var-get reward-pool) amount))
    
    (ok amount)
  )
)

;; Read-only functions

;; Get farmer reward summary
(define-read-only (get-farmer-rewards (farmer principal))
  (map-get? farmer-rewards farmer)
)

;; Get reward record details
(define-read-only (get-reward-record (reward-id uint))
  (map-get? reward-records reward-id)
)

;; Get batch reward info
(define-read-only (get-batch-reward-info (batch-id (buff 32)))
  (map-get? batch-rewards batch-id)
)

;; Get contributor information
(define-read-only (get-contributor-info (contributor principal))
  (map-get? premium-contributors contributor)
)

;; Check if principal is reward admin
(define-read-only (is-reward-admin (admin principal))
  (default-to false (map-get? reward-admins admin))
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    reward-pool: (var-get reward-pool),
    total-distributed: (var-get total-distributed),
    total-rewards: (var-get reward-counter),
    is-paused: (var-get contract-paused),
    contract-owner: CONTRACT-OWNER
  }
)

;; Get reward calculation preview
(define-read-only (preview-reward-calculation
    (quantity-kg uint)
    (quality-score uint)
    (cert-count uint)
  )
  (let (
    (base-reward (* quantity-kg BASE-PREMIUM-RATE))
    (quality-bonus (* quality-score QUALITY-MULTIPLIER))
    (cert-bonus (* cert-count CERTIFICATION-BONUS))
    (total-reward (+ base-reward quality-bonus cert-bonus))
  )
    {
      base-reward: base-reward,
      quality-bonus: quality-bonus,
      certification-bonus: cert-bonus,
      total-reward: total-reward,
      pool-sufficient: (>= (var-get reward-pool) total-reward)
    }
  )
)

;; Private helper functions

;; Helper for bulk reward claiming
(define-private (claim-single-reward (reward-id uint))
  (match (map-get? reward-records reward-id)
    reward-info
    (if (and (not (get is-claimed reward-info)) 
             (>= (var-get reward-pool) (get total-reward reward-info)))
      (ok reward-id)
      (err ERR-ALREADY-CLAIMED)
    )
    (err ERR-REWARD-NOT-FOUND)
  )
)


;; title: farmer-rewards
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

