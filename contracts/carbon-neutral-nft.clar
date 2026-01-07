;; Carbon-Neutral NFT Platform
;; A platform where every NFT is backed by verified carbon offset purchases

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-token-not-found (err u102))
(define-constant err-listing-not-found (err u103))
(define-constant err-insufficient-payment (err u104))
(define-constant err-token-already-listed (err u105))
(define-constant err-cannot-buy-own-nft (err u106))
(define-constant err-minimum-carbon-offset (err u107))
(define-constant err-invalid-carbon-offset (err u108))
(define-constant err-platform-paused (err u109))
(define-constant err-invalid-price (err u110))
(define-constant err-transfer-failed (err u111))
(define-constant err-already-initialized (err u112))
(define-constant err-invalid-verification-id (err u113))
(define-constant err-nft-already-exists (err u114))
(define-constant err-token-listed (err u115))

;; Data Variables
(define-data-var token-id-nonce uint u0)
(define-data-var minimum-carbon-offset uint u1000) ;; 1000kg minimum CO2 offset
(define-data-var platform-fee-percentage uint u250) ;; 2.5% platform fee (basis points)
(define-data-var minting-fee uint u1000000) ;; 1 STX minting fee
(define-data-var platform-paused bool false)
(define-data-var total-carbon-offset uint u0)
(define-data-var total-minted uint u0)
(define-data-var total-marketplace-volume uint u0)

;; Data Maps
(define-map nft-data
  { token-id: uint }
  {
    owner: principal,
    token-uri: (string-ascii 256),
    carbon-offset-kg: uint,
    verification-id: (string-ascii 128),
    minted-at-height: uint,
    carbon-offset-verified: bool
  }
)

(define-map carbon-offset-records
  { verification-id: (string-ascii 128) }
  {
    amount-kg: uint,
    token-id: uint,
    verified-at-height: uint,
    verifier: principal
  }
)

(define-map marketplace-listings
  { token-id: uint }
  {
    seller: principal,
    price: uint,
    listed-at-height: uint
  }
)

(define-map user-nft-count
  { owner: principal }
  { count: uint }
)

(define-map verified-carbon-providers
  { provider: principal }
  { verified: bool }
)

;; Read-only functions
(define-read-only (get-token-owner (token-id uint))
  (ok (get owner (map-get? nft-data { token-id: token-id })))
)

(define-read-only (get-token-uri (token-id uint))
  (ok (get token-uri (map-get? nft-data { token-id: token-id })))
)

(define-read-only (get-token-carbon-offset (token-id uint))
  (ok (get carbon-offset-kg (map-get? nft-data { token-id: token-id })))
)

(define-read-only (get-nft-details (token-id uint))
  (ok (map-get? nft-data { token-id: token-id }))
)

(define-read-only (get-carbon-offset-record (verification-id (string-ascii 128)))
  (ok (map-get? carbon-offset-records { verification-id: verification-id }))
)

(define-read-only (get-listing (token-id uint))
  (ok (map-get? marketplace-listings { token-id: token-id }))
)

(define-read-only (get-user-nft-count (owner principal))
  (default-to u0 (get count (map-get? user-nft-count { owner: owner })))
)

(define-read-only (get-platform-stats)
  (ok {
    total-minted: (var-get total-minted),
    total-carbon-offset: (var-get total-carbon-offset),
    total-volume: (var-get total-marketplace-volume),
    minimum-carbon-offset: (var-get minimum-carbon-offset),
    minting-fee: (var-get minting-fee),
    platform-fee: (var-get platform-fee-percentage),
    paused: (var-get platform-paused)
  })
)

(define-read-only (get-minimum-carbon-offset)
  (ok (var-get minimum-carbon-offset))
)

(define-read-only (get-minting-fee)
  (ok (var-get minting-fee))
)

(define-read-only (get-platform-fee-percentage)
  (ok (var-get platform-fee-percentage))
)

(define-read-only (is-platform-paused)
  (ok (var-get platform-paused))
)

(define-read-only (get-total-carbon-offset)
  (ok (var-get total-carbon-offset))
)

(define-read-only (is-carbon-provider-verified (provider principal))
  (default-to false (get verified (map-get? verified-carbon-providers { provider: provider })))
)

;; Private functions
(define-private (increment-user-nft-count (owner principal))
  (let
    (
      (current-count (get-user-nft-count owner))
    )
    (map-set user-nft-count
      { owner: owner }
      { count: (+ current-count u1) }
    )
  )
)

(define-private (decrement-user-nft-count (owner principal))
  (let
    (
      (current-count (get-user-nft-count owner))
    )
    (if (> current-count u0)
      (map-set user-nft-count
        { owner: owner }
        { count: (- current-count u1) }
      )
      false
    )
  )
)

(define-private (calculate-platform-fee (price uint))
  (/ (* price (var-get platform-fee-percentage)) u10000)
)

;; Public functions
(define-public (mint-carbon-neutral-nft 
    (token-uri (string-ascii 256))
    (carbon-offset-kg uint)
    (verification-id (string-ascii 128))
  )
  (let
    (
      (new-token-id (+ (var-get token-id-nonce) u1))
      (minting-fee-amount (var-get minting-fee))
    )
    (asserts! (not (var-get platform-paused)) err-platform-paused)
    (asserts! (>= carbon-offset-kg (var-get minimum-carbon-offset)) err-minimum-carbon-offset)
    (asserts! (> carbon-offset-kg u0) err-invalid-carbon-offset)
    (asserts! (> (len verification-id) u0) err-invalid-verification-id)
    (asserts! (is-none (map-get? nft-data { token-id: new-token-id })) err-nft-already-exists)
    
    ;; Transfer minting fee
    (try! (stx-transfer? minting-fee-amount tx-sender contract-owner))
    
    ;; Create NFT record
    (map-set nft-data
      { token-id: new-token-id }
      {
        owner: tx-sender,
        token-uri: token-uri,
        carbon-offset-kg: carbon-offset-kg,
        verification-id: verification-id,
        minted-at-height: stacks-block-height,
        carbon-offset-verified: false
      }
    )
    
    ;; Create carbon offset record
    (map-set carbon-offset-records
      { verification-id: verification-id }
      {
        amount-kg: carbon-offset-kg,
        token-id: new-token-id,
        verified-at-height: stacks-block-height,
        verifier: contract-owner
      }
    )
    
    ;; Update counters
    (var-set token-id-nonce new-token-id)
    (var-set total-minted (+ (var-get total-minted) u1))
    (var-set total-carbon-offset (+ (var-get total-carbon-offset) carbon-offset-kg))
    (increment-user-nft-count tx-sender)
    
    (ok new-token-id)
  )
)

(define-public (transfer-nft (token-id uint) (recipient principal))
  (let
    (
      (nft-info (unwrap! (map-get? nft-data { token-id: token-id }) err-token-not-found))
      (current-owner (get owner nft-info))
    )
    (asserts! (not (var-get platform-paused)) err-platform-paused)
    (asserts! (is-eq tx-sender current-owner) err-not-token-owner)
    (asserts! (is-none (map-get? marketplace-listings { token-id: token-id })) err-token-listed)
    
    ;; Update NFT owner
    (map-set nft-data
      { token-id: token-id }
      (merge nft-info { owner: recipient })
    )
    
    ;; Update user counts
    (decrement-user-nft-count current-owner)
    (increment-user-nft-count recipient)
    
    (ok true)
  )
)

(define-public (list-nft-for-sale (token-id uint) (price uint))
  (let
    (
      (nft-info (unwrap! (map-get? nft-data { token-id: token-id }) err-token-not-found))
    )
    (asserts! (not (var-get platform-paused)) err-platform-paused)
    (asserts! (is-eq tx-sender (get owner nft-info)) err-not-token-owner)
    (asserts! (> price u0) err-invalid-price)
    (asserts! (is-none (map-get? marketplace-listings { token-id: token-id })) err-token-already-listed)
    
    (map-set marketplace-listings
      { token-id: token-id }
      {
        seller: tx-sender,
        price: price,
        listed-at-height: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (delist-nft (token-id uint))
  (let
    (
      (listing (unwrap! (map-get? marketplace-listings { token-id: token-id }) err-listing-not-found))
    )
    (asserts! (is-eq tx-sender (get seller listing)) err-not-token-owner)
    
    (map-delete marketplace-listings { token-id: token-id })
    (ok true)
  )
)

(define-public (purchase-nft (token-id uint))
  (let
    (
      (listing (unwrap! (map-get? marketplace-listings { token-id: token-id }) err-listing-not-found))
      (nft-info (unwrap! (map-get? nft-data { token-id: token-id }) err-token-not-found))
      (seller (get seller listing))
      (price (get price listing))
      (platform-fee (calculate-platform-fee price))
      (seller-proceeds (- price platform-fee))
    )
    (asserts! (not (var-get platform-paused)) err-platform-paused)
    (asserts! (not (is-eq tx-sender seller)) err-cannot-buy-own-nft)
    
    ;; Transfer payment to seller
    (try! (stx-transfer? seller-proceeds tx-sender seller))
    
    ;; Transfer platform fee
    (try! (stx-transfer? platform-fee tx-sender contract-owner))
    
    ;; Transfer NFT ownership
    (map-set nft-data
      { token-id: token-id }
      (merge nft-info { owner: tx-sender })
    )
    
    ;; Remove listing
    (map-delete marketplace-listings { token-id: token-id })
    
    ;; Update user counts
    (decrement-user-nft-count seller)
    (increment-user-nft-count tx-sender)
    
    ;; Update volume
    (var-set total-marketplace-volume (+ (var-get total-marketplace-volume) price))
    
    (ok true)
  )
)

(define-public (verify-carbon-offset (token-id uint))
  (let
    (
      (nft-info (unwrap! (map-get? nft-data { token-id: token-id }) err-token-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set nft-data
      { token-id: token-id }
      (merge nft-info { carbon-offset-verified: true })
    )
    
    (ok true)
  )
)

(define-public (add-verified-carbon-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set verified-carbon-providers
      { provider: provider }
      { verified: true }
    )
    
    (ok true)
  )
)

(define-public (remove-verified-carbon-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-delete verified-carbon-providers { provider: provider })
    (ok true)
  )
)

(define-public (set-minimum-carbon-offset (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-minimum u0) err-invalid-carbon-offset)
    
    (var-set minimum-carbon-offset new-minimum)
    (ok true)
  )
)

(define-public (set-minting-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (var-set minting-fee new-fee)
    (ok true)
  )
)

(define-public (set-platform-fee-percentage (new-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-percentage u1000) err-invalid-price) ;; Max 10% fee
    
    (var-set platform-fee-percentage new-percentage)
    (ok true)
  )
)

(define-public (toggle-platform-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (var-set platform-paused (not (var-get platform-paused)))
    (ok (var-get platform-paused))
  )
)

(define-public (withdraw-platform-fees (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (ok true)
  )
)

;; title: carbon-neutral-nft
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

