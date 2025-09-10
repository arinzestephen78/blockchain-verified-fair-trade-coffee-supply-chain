;; Coffee Passport Smart Contract
;; Digital identity and supply chain tracking for fair trade coffee batches

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-BATCH-NOT-FOUND (err u301))
(define-constant ERR-BATCH-EXISTS (err u302))
(define-constant ERR-INVALID-DATA (err u303))
(define-constant ERR-CERTIFICATION-EXISTS (err u304))
(define-constant ERR-INVALID-FARMER (err u305))
(define-constant ERR-INVALID-QUALITY-SCORE (err u306))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-QUALITY-SCORE u100)
(define-constant MIN-QUALITY-SCORE u0)
(define-constant MAX-EVENT-HISTORY u50)

;; Data variables
(define-data-var batch-counter uint u0)
(define-data-var certification-counter uint u0)
(define-data-var event-counter uint u0)

;; Coffee batch passport - core identity
(define-map coffee-batches (buff 32) {
  farmer: principal,
  farm-name: (string-ascii 100),
  origin: (string-ascii 100),
  variety: (string-ascii 50),
  harvest-date: uint,
  quantity-kg: uint,
  processing-method: (string-ascii 50),
  created-at: uint,
  current-holder: principal,
  status: (string-ascii 20)
})

;; Quality certifications for batches
(define-map batch-certifications {batch-id: (buff 32), cert-type: (string-ascii 50)} {
  certifier: principal,
  quality-score: uint,
  certification-date: uint,
  expiry-date: uint,
  notes: (string-ascii 300),
  is-active: bool
})

;; Supply chain event tracking
(define-map supply-chain-events uint {
  batch-id: (buff 32),
  event-type: (string-ascii 30),
  actor: principal,
  location: (string-ascii 100),
  timestamp: uint,
  description: (string-ascii 200),
  quality-data: (optional uint)
})

;; Farmer registration and verification
(define-map registered-farmers principal {
  name: (string-ascii 100),
  farm-location: (string-ascii 150),
  certification-level: (string-ascii 30),
  registration-date: uint,
  total-batches: uint,
  is-active: bool
})

;; Authorized certifiers
(define-map authorized-certifiers principal {
  organization: (string-ascii 100),
  certification-types: (list 10 (string-ascii 50)),
  authorized-date: uint,
  is-active: bool
})

;; Batch event history counter
(define-map batch-event-count (buff 32) uint)

;; Initialize contract owner as authorized certifier
(map-set authorized-certifiers CONTRACT-OWNER {
  organization: "Contract Admin",
  certification-types: (list "FAIR-TRADE" "ORGANIC" "QUALITY"),
  authorized-date: u0,
  is-active: true
})

;; Public functions

;; Register a new farmer
(define-public (register-farmer 
    (name (string-ascii 100)) 
    (farm-location (string-ascii 150)) 
    (certification-level (string-ascii 30))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    (asserts! (> (len farm-location) u0) ERR-INVALID-DATA)
    
    ;; Check if farmer not already registered
    (asserts! (is-none (map-get? registered-farmers tx-sender)) ERR-INVALID-FARMER)
    
    ;; Register farmer
    (map-set registered-farmers tx-sender {
      name: name,
      farm-location: farm-location,
      certification-level: certification-level,
      registration-date: current-time,
      total-batches: u0,
      is-active: true
    })
    
    (ok true)
  )
)

;; Create coffee batch passport
(define-public (create-batch-passport
    (batch-id (buff 32))
    (farm-name (string-ascii 100))
    (origin (string-ascii 100))
    (variety (string-ascii 50))
    (harvest-date uint)
    (quantity-kg uint)
    (processing-method (string-ascii 50))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (farmer-info (unwrap! (map-get? registered-farmers tx-sender) ERR-NOT-AUTHORIZED))
    (batch-counter-val (var-get batch-counter))
  )
    ;; Validate farmer is registered and active
    (asserts! (get is-active farmer-info) ERR-NOT-AUTHORIZED)
    
    ;; Validate inputs
    (asserts! (> quantity-kg u0) ERR-INVALID-DATA)
    (asserts! (> (len farm-name) u0) ERR-INVALID-DATA)
    (asserts! (> (len origin) u0) ERR-INVALID-DATA)
    
    ;; Ensure batch doesn't already exist
    (asserts! (is-none (map-get? coffee-batches batch-id)) ERR-BATCH-EXISTS)
    
    ;; Create batch passport
    (map-set coffee-batches batch-id {
      farmer: tx-sender,
      farm-name: farm-name,
      origin: origin,
      variety: variety,
      harvest-date: harvest-date,
      quantity-kg: quantity-kg,
      processing-method: processing-method,
      created-at: current-time,
      current-holder: tx-sender,
      status: "HARVESTED"
    })
    
    ;; Initialize event counter for batch
    (map-set batch-event-count batch-id u0)
    
    ;; Log initial harvest event
    (add-supply-chain-event batch-id "HARVEST" tx-sender origin "Coffee batch harvested" (some quantity-kg))
    
    ;; Update farmer's total batches
    (map-set registered-farmers tx-sender {
      name: (get name farmer-info),
      farm-location: (get farm-location farmer-info),
      certification-level: (get certification-level farmer-info),
      registration-date: (get registration-date farmer-info),
      total-batches: (+ (get total-batches farmer-info) u1),
      is-active: (get is-active farmer-info)
    })
    
    ;; Update global counter
    (var-set batch-counter (+ batch-counter-val u1))
    
    (ok batch-counter-val)
  )
)

;; Add certification to batch
(define-public (add-certification
    (batch-id (buff 32))
    (cert-type (string-ascii 50))
    (quality-score uint)
    (expiry-date uint)
    (notes (string-ascii 300))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (certifier-info (unwrap! (map-get? authorized-certifiers tx-sender) ERR-NOT-AUTHORIZED))
    (batch-info (unwrap! (map-get? coffee-batches batch-id) ERR-BATCH-NOT-FOUND))
  )
    ;; Validate certifier is authorized and active
    (asserts! (get is-active certifier-info) ERR-NOT-AUTHORIZED)
    
    ;; Validate quality score
    (asserts! (and (>= quality-score MIN-QUALITY-SCORE) (<= quality-score MAX-QUALITY-SCORE)) ERR-INVALID-QUALITY-SCORE)
    
    ;; Check if certification doesn't already exist
    (asserts! (is-none (map-get? batch-certifications {batch-id: batch-id, cert-type: cert-type})) ERR-CERTIFICATION-EXISTS)
    
    ;; Add certification
    (map-set batch-certifications {batch-id: batch-id, cert-type: cert-type} {
      certifier: tx-sender,
      quality-score: quality-score,
      certification-date: current-time,
      expiry-date: expiry-date,
      notes: notes,
      is-active: true
    })
    
    ;; Log certification event
    (add-supply-chain-event batch-id "CERTIFICATION" tx-sender "Certification Center" (concat "Certified: " cert-type) (some quality-score))
    
    ;; Update certification counter
    (var-set certification-counter (+ (var-get certification-counter) u1))
    
    (ok true)
  )
)

;; Transfer batch custody
(define-public (transfer-batch-custody
    (batch-id (buff 32))
    (new-holder principal)
    (location (string-ascii 100))
    (description (string-ascii 200))
  )
  (let (
    (batch-info (unwrap! (map-get? coffee-batches batch-id) ERR-BATCH-NOT-FOUND))
  )
    ;; Validate sender is current holder
    (asserts! (is-eq tx-sender (get current-holder batch-info)) ERR-NOT-AUTHORIZED)
    
    ;; Update batch holder
    (map-set coffee-batches batch-id {
      farmer: (get farmer batch-info),
      farm-name: (get farm-name batch-info),
      origin: (get origin batch-info),
      variety: (get variety batch-info),
      harvest-date: (get harvest-date batch-info),
      quantity-kg: (get quantity-kg batch-info),
      processing-method: (get processing-method batch-info),
      created-at: (get created-at batch-info),
      current-holder: new-holder,
      status: "IN-TRANSIT"
    })
    
    ;; Log transfer event
    (add-supply-chain-event batch-id "TRANSFER" tx-sender location description none)
    
    (ok true)
  )
)

;; Update batch status
(define-public (update-batch-status
    (batch-id (buff 32))
    (new-status (string-ascii 20))
    (location (string-ascii 100))
    (description (string-ascii 200))
  )
  (let (
    (batch-info (unwrap! (map-get? coffee-batches batch-id) ERR-BATCH-NOT-FOUND))
  )
    ;; Validate sender is current holder
    (asserts! (is-eq tx-sender (get current-holder batch-info)) ERR-NOT-AUTHORIZED)
    
    ;; Update status
    (map-set coffee-batches batch-id {
      farmer: (get farmer batch-info),
      farm-name: (get farm-name batch-info),
      origin: (get origin batch-info),
      variety: (get variety batch-info),
      harvest-date: (get harvest-date batch-info),
      quantity-kg: (get quantity-kg batch-info),
      processing-method: (get processing-method batch-info),
      created-at: (get created-at batch-info),
      current-holder: (get current-holder batch-info),
      status: new-status
    })
    
    ;; Log status update event
    (add-supply-chain-event batch-id "STATUS-UPDATE" tx-sender location description none)
    
    (ok true)
  )
)

;; Admin functions

;; Authorize new certifier
(define-public (authorize-certifier
    (certifier principal)
    (organization (string-ascii 100))
    (cert-types (list 10 (string-ascii 50)))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set authorized-certifiers certifier {
      organization: organization,
      certification-types: cert-types,
      authorized-date: current-time,
      is-active: true
    })
    
    (ok true)
  )
)

;; Read-only functions

;; Get batch passport information
(define-read-only (get-batch-passport (batch-id (buff 32)))
  (map-get? coffee-batches batch-id)
)

;; Get batch certification
(define-read-only (get-batch-certification (batch-id (buff 32)) (cert-type (string-ascii 50)))
  (map-get? batch-certifications {batch-id: batch-id, cert-type: cert-type})
)

;; Get farmer information
(define-read-only (get-farmer-info (farmer principal))
  (map-get? registered-farmers farmer)
)

;; Check if principal is authorized certifier
(define-read-only (is-authorized-certifier (certifier principal))
  (match (map-get? authorized-certifiers certifier)
    certifier-data (get is-active certifier-data)
    false
  )
)

;; Get supply chain event
(define-read-only (get-supply-chain-event (event-id uint))
  (map-get? supply-chain-events event-id)
)

;; Get batch event count
(define-read-only (get-batch-event-count (batch-id (buff 32)))
  (default-to u0 (map-get? batch-event-count batch-id))
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-batches: (var-get batch-counter),
    total-certifications: (var-get certification-counter),
    total-events: (var-get event-counter),
    contract-owner: CONTRACT-OWNER
  }
)

;; Private helper functions

;; Add supply chain event
(define-private (add-supply-chain-event
    (batch-id (buff 32))
    (event-type (string-ascii 30))
    (actor principal)
    (location (string-ascii 100))
    (description (string-ascii 200))
    (quality-data (optional uint))
  )
  (let (
    (event-id (var-get event-counter))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (batch-events (default-to u0 (map-get? batch-event-count batch-id)))
  )
    ;; Check event limit per batch
    (if (< batch-events MAX-EVENT-HISTORY)
      (begin
        ;; Add event
        (map-set supply-chain-events event-id {
          batch-id: batch-id,
          event-type: event-type,
          actor: actor,
          location: location,
          timestamp: current-time,
          description: description,
          quality-data: quality-data
        })
        
        ;; Update counters
        (var-set event-counter (+ event-id u1))
        (map-set batch-event-count batch-id (+ batch-events u1))
        
        true
      )
      false
    )
  )
)


;; title: coffee-passport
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

