;; Room Inventory Contract
;; Manages room availability, bookings, and payments

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_ROOM_NOT_FOUND (err u404))
(define-constant ERR_BOOKING_NOT_FOUND (err u405))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_NOT_AVAILABLE (err u406))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u407))
(define-constant ERR_BOOKING_EXPIRED (err u408))
(define-constant ERR_ALREADY_CHECKEDIN (err u409))
(define-constant ERR_CONTRACT_PAUSED (err u410))

;; Booking status constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_CONFIRMED "confirmed")
(define-constant STATUS_CHECKEDIN "checkedin")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_CANCELLED "cancelled")

;; Contract management
(define-data-var contract-owner principal tx-sender)
(define-data-var contract-paused bool false)
(define-data-var next-room-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var total-rooms uint u0)
(define-data-var total-bookings uint u0)

;; Room data structure
(define-map rooms
  uint
  {
    hotel-id: uint,
    room-type: (string-ascii 50),
    room-number: (string-ascii 10),
    price-per-night: uint,
    max-occupancy: uint,
    amenities: (list 5 (string-ascii 30)),
    is-available: bool,
    created-by: principal
  }
)

;; Hotel rooms mapping (hotel-id -> list of room-ids)
(define-map hotel-rooms uint (list 50 uint))

;; Booking data structure
(define-map bookings
  uint
  {
    room-id: uint,
    hotel-id: uint,
    guest: principal,
    check-in-date: uint,
    check-out-date: uint,
    total-nights: uint,
    total-amount: uint,
    payment-amount: uint,
    status: (string-ascii 20),
    booking-date: uint,
    checkin-time: (optional uint),
    special-requests: (string-ascii 200)
  }
)

;; Guest bookings mapping
(define-map guest-bookings principal (list 20 uint))

;; Room availability calendar (room-id -> list of booked dates)
(define-map room-calendar uint (list 365 uint))

;; Reviews data structure
(define-map reviews
  uint
  {
    booking-id: uint,
    reviewer: principal,
    hotel-id: uint,
    rating: uint,
    comment: (string-ascii 300),
    review-date: uint
  }
)

(define-data-var next-review-id uint u1)

;; Payment escrow
(define-map escrow principal uint)

;; Read-only functions
(define-read-only (get-room (room-id uint))
  (ok (map-get? rooms room-id))
)

(define-read-only (get-booking (booking-id uint))
  (ok (map-get? bookings booking-id))
)

(define-read-only (get-hotel-rooms (hotel-id uint))
  (ok (default-to (list) (map-get? hotel-rooms hotel-id)))
)

(define-read-only (get-guest-bookings (guest principal))
  (ok (default-to (list) (map-get? guest-bookings guest)))
)

(define-read-only (get-room-availability (room-id uint))
  (ok (default-to (list) (map-get? room-calendar room-id)))
)

(define-read-only (get-review (review-id uint))
  (ok (map-get? reviews review-id))
)

(define-read-only (get-contract-stats)
  (ok {
    total-rooms: (var-get total-rooms),
    total-bookings: (var-get total-bookings),
    next-room-id: (var-get next-room-id),
    next-booking-id: (var-get next-booking-id),
    is-paused: (var-get contract-paused)
  })
)

(define-read-only (calculate-total-cost (room-id uint) (nights uint))
  (match (map-get? rooms room-id)
    room-data (ok (* (get price-per-night room-data) nights))
    (err ERR_ROOM_NOT_FOUND)
  )
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

(define-private (add-room-to-hotel (hotel-id uint) (room-id uint))
  (let (
    (current-rooms (default-to (list) (map-get? hotel-rooms hotel-id)))
  )
    (map-set hotel-rooms hotel-id (unwrap! (as-max-len? (append current-rooms room-id) u50) ERR_INVALID_INPUT))
    (ok true)
  )
)

(define-private (add-booking-to-guest (guest principal) (booking-id uint))
  (let (
    (current-bookings (default-to (list) (map-get? guest-bookings guest)))
  )
    (map-set guest-bookings guest (unwrap! (as-max-len? (append current-bookings booking-id) u20) ERR_INVALID_INPUT))
    (ok true)
  )
)

(define-private (is-date-available (room-id uint) (check-date uint))
  (let (
    (booked-dates (default-to (list) (map-get? room-calendar room-id)))
  )
    (is-none (index-of booked-dates check-date))
  )
)

;; Public functions
(define-public (add-room
  (hotel-id uint)
  (room-type (string-ascii 50))
  (room-number (string-ascii 10))
  (price-per-night uint)
  (max-occupancy uint)
  (amenities (list 5 (string-ascii 30)))
)
  (let (
    (room-id (var-get next-room-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (> price-per-night u0) ERR_INVALID_INPUT)
    (asserts! (> max-occupancy u0) ERR_INVALID_INPUT)
    
    ;; Create room record
    (map-set rooms room-id {
      hotel-id: hotel-id,
      room-type: room-type,
      room-number: room-number,
      price-per-night: price-per-night,
      max-occupancy: max-occupancy,
      amenities: amenities,
      is-available: true,
      created-by: tx-sender
    })
    
    ;; Add room to hotel
    (unwrap! (add-room-to-hotel hotel-id room-id) ERR_INVALID_INPUT)
    
    ;; Update counters
    (var-set next-room-id (+ room-id u1))
    (var-set total-rooms (+ (var-get total-rooms) u1))
    
    (ok room-id)
  )
)

(define-public (book-room
  (room-id uint)
  (check-in-date uint)
  (check-out-date uint)
  (special-requests (string-ascii 200))
)
  (let (
    (room-data (unwrap! (map-get? rooms room-id) ERR_ROOM_NOT_FOUND))
    (booking-id (var-get next-booking-id))
    (nights (- check-out-date check-in-date))
    (total-cost (unwrap! (calculate-total-cost room-id nights) ERR_INVALID_INPUT))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (> check-out-date check-in-date) ERR_INVALID_INPUT)
    (asserts! (get is-available room-data) ERR_NOT_AVAILABLE)
    (asserts! (>= (stx-get-balance tx-sender) total-cost) ERR_INSUFFICIENT_PAYMENT)
    
    ;; Create booking record
    (map-set bookings booking-id {
      room-id: room-id,
      hotel-id: (get hotel-id room-data),
      guest: tx-sender,
      check-in-date: check-in-date,
      check-out-date: check-out-date,
      total-nights: nights,
      total-amount: total-cost,
      payment-amount: total-cost,
      status: STATUS_PENDING,
      booking-date: block-height,
      checkin-time: none,
      special-requests: special-requests
    })
    
    ;; Transfer payment to escrow
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
    
    ;; Add booking to guest's list
    (unwrap! (add-booking-to-guest tx-sender booking-id) ERR_INVALID_INPUT)
    
    ;; Update counters
    (var-set next-booking-id (+ booking-id u1))
    (var-set total-bookings (+ (var-get total-bookings) u1))
    
    (ok booking-id)
  )
)

(define-public (confirm-booking (booking-id uint))
  (let (
    (booking-data (unwrap! (map-get? bookings booking-id) ERR_BOOKING_NOT_FOUND))
    (room-data (unwrap! (map-get? rooms (get room-id booking-data)) ERR_ROOM_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get created-by room-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status booking-data) STATUS_PENDING) ERR_INVALID_INPUT)
    
    ;; Update booking status
    (map-set bookings booking-id 
      (merge booking-data { status: STATUS_CONFIRMED })
    )
    
    (ok true)
  )
)

(define-public (checkin (booking-id uint))
  (let (
    (booking-data (unwrap! (map-get? bookings booking-id) ERR_BOOKING_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guest booking-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status booking-data) STATUS_CONFIRMED) ERR_INVALID_INPUT)
    (asserts! (>= block-height (get check-in-date booking-data)) ERR_INVALID_INPUT)
    
    ;; Update booking status and checkin time
    (map-set bookings booking-id 
      (merge booking-data { 
        status: STATUS_CHECKEDIN,
        checkin-time: (some block-height)
      })
    )
    
    (ok true)
  )
)

(define-public (complete-stay (booking-id uint))
  (let (
    (booking-data (unwrap! (map-get? bookings booking-id) ERR_BOOKING_NOT_FOUND))
    (room-data (unwrap! (map-get? rooms (get room-id booking-data)) ERR_ROOM_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get created-by room-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status booking-data) STATUS_CHECKEDIN) ERR_INVALID_INPUT)
    
    ;; Update booking status
    (map-set bookings booking-id 
      (merge booking-data { status: STATUS_COMPLETED })
    )
    
    ;; Release payment from escrow to hotel owner
    (try! (as-contract (stx-transfer? (get payment-amount booking-data) tx-sender (get created-by room-data))))
    
    (ok true)
  )
)

(define-public (submit-review
  (booking-id uint)
  (rating uint)
  (comment (string-ascii 300))
)
  (let (
    (booking-data (unwrap! (map-get? bookings booking-id) ERR_BOOKING_NOT_FOUND))
    (review-id (var-get next-review-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guest booking-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status booking-data) STATUS_COMPLETED) ERR_INVALID_INPUT)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
    
    ;; Create review record
    (map-set reviews review-id {
      booking-id: booking-id,
      reviewer: tx-sender,
      hotel-id: (get hotel-id booking-data),
      rating: rating,
      comment: comment,
      review-date: block-height
    })
    
    (var-set next-review-id (+ review-id u1))
    (ok review-id)
  )
)

(define-public (cancel-booking (booking-id uint))
  (let (
    (booking-data (unwrap! (map-get? bookings booking-id) ERR_BOOKING_NOT_FOUND))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guest booking-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (is-eq (get status booking-data) STATUS_COMPLETED)) ERR_INVALID_INPUT)
    
    ;; Update booking status
    (map-set bookings booking-id 
      (merge booking-data { status: STATUS_CANCELLED })
    )
    
    ;; Refund payment (minus cancellation fee if applicable)
    (try! (as-contract (stx-transfer? (get payment-amount booking-data) tx-sender (get guest booking-data))))
    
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
