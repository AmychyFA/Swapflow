;; SwapFlow - Next-Generation Automated Market Maker
;; Decentralized exchange protocol on Stacks with Bitcoin security

;; Constants
(define-constant protocol-admin tx-sender)
(define-constant err-access-denied (err u300))
(define-constant err-operation-blocked (err u301))
(define-constant err-reserves-depleted (err u302))
(define-constant err-value-invalid (err u303))
(define-constant err-price-impact-high (err u304))
(define-constant err-amount-zero (err u305))
(define-constant err-market-exists (err u306))
(define-constant err-market-missing (err u307))
(define-constant err-funds-insufficient (err u308))

(define-constant fee-basis-points u1000)
(define-constant protocol-fee u3) ;; 0.3% fee per trade

;; State Variables
(define-data-var market-index uint u0)

;; Storage Maps
(define-map liquidity-markets
  { market-id: uint }
  {
    token-primary: principal,
    token-secondary: principal,
    reserve-primary: uint,
    reserve-secondary: uint,
    shares-outstanding: uint
  }
)

(define-map liquidity-positions
  { market-id: uint, holder: principal }
  { position-size: uint }
)

(define-map market-directory
  { administrator: principal, token-primary: principal, token-secondary: principal }
  { market-id: uint }
)

;; Read-only Functions

(define-read-only (get-market-info (market-id uint))
  (map-get? liquidity-markets { market-id: market-id })
)

(define-read-only (get-position-size (market-id uint) (holder principal))
  (default-to 
    { position-size: u0 }
    (map-get? liquidity-positions { market-id: market-id, holder: holder })
  )
)

(define-read-only (find-market-id (token-primary principal) (token-secondary principal))
  (map-get? market-directory { administrator: protocol-admin, token-primary: token-primary, token-secondary: token-secondary })
)

(define-read-only (calculate-swap-result (amount-input uint) (reserve-input uint) (reserve-output uint))
  (let
    (
      (input-after-fee (- (* amount-input (- fee-basis-points protocol-fee)) u0))
      (result-numerator (* input-after-fee reserve-output))
      (result-denominator (+ (* reserve-input fee-basis-points) input-after-fee))
    )
    (ok (/ result-numerator result-denominator))
  )
)

(define-read-only (preview-trade (market-id uint) (token-in principal) (amount-input uint))
  (let
    (
      (market-info (unwrap! (get-market-info market-id) err-market-missing))
      (token-primary (get token-primary market-info))
      (token-secondary (get token-secondary market-info))
      (reserve-primary (get reserve-primary market-info))
      (reserve-secondary (get reserve-secondary market-info))
    )
    (if (is-eq token-in token-primary)
      (calculate-swap-result amount-input reserve-primary reserve-secondary)
      (if (is-eq token-in token-secondary)
        (calculate-swap-result amount-input reserve-secondary reserve-primary)
        err-market-missing
      )
    )
  )
)

;; Helper Functions

(define-private (minimum-value (val-a uint) (val-b uint))
  (if (< val-a val-b) val-a val-b)
)

;; Public Functions

(define-public (create-market (token-primary principal) (token-secondary principal) (amount-primary uint) (amount-secondary uint))
  (let
    (
      (new-market-id (var-get market-index))
      (initial-shares (sqrti (* amount-primary amount-secondary)))
    )
    (asserts! (> amount-primary u0) err-amount-zero)
    (asserts! (> amount-secondary u0) err-amount-zero)
    (asserts! (is-none (find-market-id token-primary token-secondary)) err-market-exists)
    
    ;; Create liquidity market
    (map-set liquidity-markets
      { market-id: new-market-id }
      {
        token-primary: token-primary,
        token-secondary: token-secondary,
        reserve-primary: amount-primary,
        reserve-secondary: amount-secondary,
        shares-outstanding: initial-shares
      }
    )
    
    ;; Register market in directory
    (map-set market-directory
      { administrator: protocol-admin, token-primary: token-primary, token-secondary: token-secondary }
      { market-id: new-market-id }
    )
    
    ;; Allocate shares to creator
    (map-set liquidity-positions
      { market-id: new-market-id, holder: tx-sender }
      { position-size: initial-shares }
    )
    
    ;; Increment market index
    (var-set market-index (+ new-market-id u1))
    
    (ok new-market-id)
  )
)

(define-public (provide-liquidity (market-id uint) (amount-primary uint) (amount-secondary uint) (min-shares uint))
  (let
    (
      (market-info (unwrap! (get-market-info market-id) err-market-missing))
      (reserve-primary (get reserve-primary market-info))
      (reserve-secondary (get reserve-secondary market-info))
      (shares-outstanding (get shares-outstanding market-info))
      (shares-minted (minimum-value 
        (/ (* amount-primary shares-outstanding) reserve-primary)
        (/ (* amount-secondary shares-outstanding) reserve-secondary)
      ))
      (holder-position (get position-size (get-position-size market-id tx-sender)))
    )
    (asserts! (> amount-primary u0) err-amount-zero)
    (asserts! (> amount-secondary u0) err-amount-zero)
    (asserts! (>= shares-minted min-shares) err-price-impact-high)
    
    ;; Update market reserves
    (map-set liquidity-markets
      { market-id: market-id }
      (merge market-info {
        reserve-primary: (+ reserve-primary amount-primary),
        reserve-secondary: (+ reserve-secondary amount-secondary),
        shares-outstanding: (+ shares-outstanding shares-minted)
      })
    )
    
    ;; Update holder position
    (map-set liquidity-positions
      { market-id: market-id, holder: tx-sender }
      { position-size: (+ holder-position shares-minted) }
    )
    
    (ok shares-minted)
  )
)

(define-public (remove-liquidity (market-id uint) (shares-to-burn uint) (min-primary uint) (min-secondary uint))
  (let
    (
      (market-info (unwrap! (get-market-info market-id) err-market-missing))
      (reserve-primary (get reserve-primary market-info))
      (reserve-secondary (get reserve-secondary market-info))
      (shares-outstanding (get shares-outstanding market-info))
      (holder-position (get position-size (get-position-size market-id tx-sender)))
      (returned-primary (/ (* shares-to-burn reserve-primary) shares-outstanding))
      (returned-secondary (/ (* shares-to-burn reserve-secondary) shares-outstanding))
    )
    (asserts! (> shares-to-burn u0) err-amount-zero)
    (asserts! (>= holder-position shares-to-burn) err-funds-insufficient)
    (asserts! (>= returned-primary min-primary) err-price-impact-high)
    (asserts! (>= returned-secondary min-secondary) err-price-impact-high)
    
    ;; Update market reserves
    (map-set liquidity-markets
      { market-id: market-id }
      (merge market-info {
        reserve-primary: (- reserve-primary returned-primary),
        reserve-secondary: (- reserve-secondary returned-secondary),
        shares-outstanding: (- shares-outstanding shares-to-burn)
      })
    )
    
    ;; Update holder position
    (map-set liquidity-positions
      { market-id: market-id, holder: tx-sender }
      { position-size: (- holder-position shares-to-burn) }
    )
    
    (ok { returned-primary: returned-primary, returned-secondary: returned-secondary })
  )
)

(define-public (execute-swap-primary (market-id uint) (amount-in uint) (min-amount-out uint))
  (let
    (
      (market-info (unwrap! (get-market-info market-id) err-market-missing))
      (reserve-primary (get reserve-primary market-info))
      (reserve-secondary (get reserve-secondary market-info))
      (amount-out (unwrap! (calculate-swap-result amount-in reserve-primary reserve-secondary) err-value-invalid))
    )
    (asserts! (> amount-in u0) err-amount-zero)
    (asserts! (>= amount-out min-amount-out) err-price-impact-high)
    
    ;; Update market reserves
    (map-set liquidity-markets
      { market-id: market-id }
      (merge market-info {
        reserve-primary: (+ reserve-primary amount-in),
        reserve-secondary: (- reserve-secondary amount-out)
      })
    )
    
    (ok amount-out)
  )
)

(define-public (execute-swap-secondary (market-id uint) (amount-in uint) (min-amount-out uint))
  (let
    (
      (market-info (unwrap! (get-market-info market-id) err-market-missing))
      (reserve-primary (get reserve-primary market-info))
      (reserve-secondary (get reserve-secondary market-info))
      (amount-out (unwrap! (calculate-swap-result amount-in reserve-secondary reserve-primary) err-value-invalid))
    )
    (asserts! (> amount-in u0) err-amount-zero)
    (asserts! (>= amount-out min-amount-out) err-price-impact-high)
    
    ;; Update market reserves
    (map-set liquidity-markets
      { market-id: market-id }
      (merge market-info {
        reserve-primary: (- reserve-primary amount-out),
        reserve-secondary: (+ reserve-secondary amount-in)
      })
    )
    
    (ok amount-out)
  )
)
