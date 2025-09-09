;; Hotel Registry Contract
;; Manages hotel registration, verification, and metadata

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_HOTEL_NOT_FOUND (err u404))
(define-constant ERR_HOTEL_EXISTS (err u405))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_NOT_OWNER (err u403))
(define-constant ERR_ALREADY_VERIFIED (err u406))
(define-constant ERR_CONTRACT_PAUSED (err u407))

;; Contract management
(define-data-var contract-owner principal tx-sender)
(define-data-var contract-paused bool false)
(define-data-var next-hotel-id uint u1)
(define-data-var total-hotels uint u0)

;; Hotel data structure
(define-map hotels
  uint
  {
    name: (string-ascii 100),
    owner: principal,
    location: (string-ascii 200),
    description: (string-ascii 500),
    amenities: (list 10 (string-ascii 50)),
    contact-info: (string-ascii 200),
    is-verified: bool,
    is-active: bool,
    registration-date: uint,
    total-rooms: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

;; Hotel owner mapping
(define-map hotel-owners principal (list 10 uint))

;; Hotel verification requests
(define-map verification-requests
  uint
  {
    hotel-id: uint,
    requested-by: principal,
    request-date: uint,
    documents: (string-ascii 300),
    status: (string-ascii 20)
  }
)

(define-data-var next-verification-id uint u1)

;; Read-only functions
(define-read-only (get-hotel (hotel-id uint))
  (ok (map-get? hotels hotel-id))
)

(define-read-only (get-hotels-by-owner (owner principal))
  (ok (default-to (list) (map-get? hotel-owners owner)))
)

(define-read-only (get-verification-request (request-id uint))
  (ok (map-get? verification-requests request-id))
)

(define-read-only (get-contract-info)
  (ok {
    total-hotels: (var-get total-hotels),
    next-hotel-id: (var-get next-hotel-id),
    is-paused: (var-get contract-paused),
    owner: (var-get contract-owner)
  })
)

(define-read-only (is-hotel-verified (hotel-id uint))
  (match (map-get? hotels hotel-id)
    hotel-data (ok (get is-verified hotel-data))
    (err ERR_HOTEL_NOT_FOUND)
  )
)

(define-read-only (get-hotel-rating (hotel-id uint))
  (match (map-get? hotels hotel-id)
    hotel-data 
      (let (
        (sum (get rating-sum hotel-data))
        (count (get rating-count hotel-data))
      )
        (if (> count u0)
          (ok (/ sum count))
          (ok u0)
        )
      )
    (err ERR_HOTEL_NOT_FOUND)
  )
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

(define-private (is-hotel-owner (hotel-id uint))
  (match (map-get? hotels hotel-id)
    hotel-data (is-eq tx-sender (get owner hotel-data))
    false
  )
)

(define-private (add-hotel-to-owner (owner principal) (hotel-id uint))
  (let (
    (current-hotels (default-to (list) (map-get? hotel-owners owner)))
  )
    (map-set hotel-owners owner (unwrap! (as-max-len? (append current-hotels hotel-id) u10) ERR_INVALID_INPUT))
    (ok true)
  )
)

;; Public functions
(define-public (register-hotel
  (name (string-ascii 100))
  (location (string-ascii 200))
  (description (string-ascii 500))
  (amenities (list 10 (string-ascii 50)))
  (contact-info (string-ascii 200))
)
  (let (
    (hotel-id (var-get next-hotel-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len location) u0) ERR_INVALID_INPUT)
    
    ;; Create hotel record
    (map-set hotels hotel-id {
      name: name,
      owner: tx-sender,
      location: location,
      description: description,
      amenities: amenities,
      contact-info: contact-info,
      is-verified: false,
      is-active: true,
      registration-date: block-height,
      total-rooms: u0,
      rating-sum: u0,
      rating-count: u0
    })
    
    ;; Add to owner's hotel list
    (unwrap! (add-hotel-to-owner tx-sender hotel-id) ERR_INVALID_INPUT)
    
    ;; Update counters
    (var-set next-hotel-id (+ hotel-id u1))
    (var-set total-hotels (+ (var-get total-hotels) u1))
    
    (ok hotel-id)
  )
)

(define-public (update-hotel-info
  (hotel-id uint)
  (name (string-ascii 100))
  (location (string-ascii 200))
  (description (string-ascii 500))
  (amenities (list 10 (string-ascii 50)))
  (contact-info (string-ascii 200))
)
  (let (
    (hotel-data (unwrap! (map-get? hotels hotel-id) ERR_HOTEL_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-hotel-owner hotel-id) ERR_NOT_OWNER)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    
    (map-set hotels hotel-id 
      (merge hotel-data {
        name: name,
        location: location,
        description: description,
        amenities: amenities,
        contact-info: contact-info
      })
    )
    (ok true)
  )
)

(define-public (request-verification (hotel-id uint) (documents (string-ascii 300)))
  (let (
    (request-id (var-get next-verification-id))
    (hotel-data (unwrap! (map-get? hotels hotel-id) ERR_HOTEL_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-hotel-owner hotel-id) ERR_NOT_OWNER)
    (asserts! (not (get is-verified hotel-data)) ERR_ALREADY_VERIFIED)
    
    (map-set verification-requests request-id {
      hotel-id: hotel-id,
      requested-by: tx-sender,
      request-date: block-height,
      documents: documents,
      status: "pending"
    })
    
    (var-set next-verification-id (+ request-id u1))
    (ok request-id)
  )
)

(define-public (verify-hotel (hotel-id uint))
  (let (
    (hotel-data (unwrap! (map-get? hotels hotel-id) ERR_HOTEL_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    
    (map-set hotels hotel-id 
      (merge hotel-data { is-verified: true })
    )
    (ok true)
  )
)

(define-public (add-rating (hotel-id uint) (rating uint))
  (let (
    (hotel-data (unwrap! (map-get? hotels hotel-id) ERR_HOTEL_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
    
    (map-set hotels hotel-id 
      (merge hotel-data {
        rating-sum: (+ (get rating-sum hotel-data) rating),
        rating-count: (+ (get rating-count hotel-data) u1)
      })
    )
    (ok true)
  )
)

(define-public (toggle-hotel-status (hotel-id uint))
  (let (
    (hotel-data (unwrap! (map-get? hotels hotel-id) ERR_HOTEL_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-hotel-owner hotel-id) ERR_NOT_OWNER)
    
    (map-set hotels hotel-id 
      (merge hotel-data { is-active: (not (get is-active hotel-data)) })
    )
    (ok true)
  )
)

;; Admin functions
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)
