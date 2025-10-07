;; DeFi Liquidation Shield Protocol Smart Contract
;; 
;; An automated risk management system for decentralized lending positions that prevents
;; liquidations through real-time monitoring, predictive analytics, and emergency interventions.
;; Users can customize protection levels, enable automatic collateral top-ups, and leverage
;; a community-funded emergency reserve to stabilize at-risk positions during market volatility.

;; Protocol administrator address
(define-constant contract-owner tx-sender)

;; Operation error codes
(define-constant ERR-UNAUTHORIZED (err u1001))
(define-constant ERR-INSUFFICIENT-FUNDS (err u1002))
(define-constant ERR-POSITION-MISSING (err u1003))
(define-constant ERR-INVALID-VALUE (err u1004))
(define-constant ERR-COLLATERAL-TOO-LOW (err u1005))
(define-constant ERR-PROTECTION-ACTIVE (err u1006))
(define-constant ERR-PROTECTION-INACTIVE (err u1007))
(define-constant ERR-THRESHOLD-OUT-OF-RANGE (err u1008))
(define-constant ERR-RESERVE-DEPLETED (err u1009))
(define-constant ERR-PROTOCOL-SUSPENDED (err u1010))
(define-constant ERR-INVALID-USER (err u1011))
(define-constant ERR-INVALID-CONTACT (err u1012))

;; Risk parameters and thresholds
(define-constant safe-collateral-ratio u1500)
(define-constant liquidation-threshold u1200)
(define-constant service-fee-basis-points u100)
(define-constant basis-point-scale u10000)
(define-constant max-rescue-amount u1000000000000)

;; Global protocol state
(define-data-var is-protocol-active bool true)
(define-data-var total-protected-value uint u0)
(define-data-var emergency-reserve-balance uint u0)
(define-data-var next-liquidation-id uint u1)

;; User position tracking
(define-map positions
  principal
  {
    collateral-amount: uint,
    debt-amount: uint,
    is-protected: bool,
    last-update-height: uint,
    fees-paid: uint
  }
)

;; User protection configuration
(define-map protection-config
  principal
  {
    auto-topup-enabled: bool,
    emergency-delegate: (optional principal),
    max-intervention-amount: uint,
    alert-threshold: uint
  }
)

;; Liquidation event history
(define-map liquidation-records
  uint
  {
    user-address: principal,
    debt-liquidated: uint,
    collateral-seized: uint,
    block-height: uint,
    had-protection: bool
  }
)

;; Retrieve position data for a user
(define-read-only (get-position (user principal))
  (default-to
    {
      collateral-amount: u0,
      debt-amount: u0,
      is-protected: false,
      last-update-height: u0,
      fees-paid: u0
    }
    (map-get? positions user)
  )
)

;; Calculate health ratio as percentage (10000 = 100%)
(define-read-only (get-health-ratio (user principal))
  (let (
    (position (get-position user))
    (collateral (get collateral-amount position))
    (debt (get debt-amount position))
  )
    (if (is-eq debt u0)
      (ok u0)
      (ok (/ (* collateral basis-point-scale) debt))
    )
  )
)

;; Check if position is at risk of liquidation
(define-read-only (is-at-risk (user principal))
  (let (
    (health-result (get-health-ratio user))
  )
    (if (is-ok health-result)
      (let (
        (ratio (unwrap-panic health-result))
      )
        (ok (< ratio liquidation-threshold))
      )
      (err ERR-POSITION-MISSING)
    )
  )
)

;; Get user protection settings
(define-read-only (get-protection-settings (user principal))
  (default-to
    {
      auto-topup-enabled: false,
      emergency-delegate: none,
      max-intervention-amount: u0,
      alert-threshold: u1300
    }
    (map-get? protection-config user)
  )
)

;; Calculate fee for protection service
(define-read-only (calculate-service-fee (collateral-value uint))
  (/ (* collateral-value service-fee-basis-points) basis-point-scale)
)

;; Get protocol metrics and status
(define-read-only (get-protocol-stats)
  {
    total-protected-value: (var-get total-protected-value),
    emergency-reserve-balance: (var-get emergency-reserve-balance),
    is-protocol-active: (var-get is-protocol-active),
    safe-collateral-ratio: safe-collateral-ratio,
    liquidation-threshold: liquidation-threshold,
    total-liquidations: (- (var-get next-liquidation-id) u1)
  }
)

;; Retrieve liquidation event details
(define-read-only (get-liquidation-record (event-id uint))
  (map-get? liquidation-records event-id)
)

;; Validate address is not the sender
(define-private (is-different-user (address principal))
  (not (is-eq address tx-sender))
)

;; Validate optional delegate address
(define-private (is-valid-delegate (delegate (optional principal)))
  (match delegate
    addr (is-different-user addr)
    true
  )
)

;; Check protocol is operational
(define-private (require-active-protocol)
  (ok (asserts! (var-get is-protocol-active) ERR-PROTOCOL-SUSPENDED))
)

;; Add collateral to position
(define-public (add-collateral (amount uint))
  (let (
    (current-position (get-position tx-sender))
    (new-collateral (+ (get collateral-amount current-position) amount))
  )
    (asserts! (> amount u0) ERR-INVALID-VALUE)
    (try! (require-active-protocol))
    
    ;; Transfer collateral from user
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update position with new collateral
    (map-set positions tx-sender
      (merge current-position {
        collateral-amount: new-collateral,
        last-update-height: block-height
      })
    )
    
    ;; Update protocol totals
    (var-set total-protected-value 
      (+ (var-get total-protected-value) amount))
    
    (ok new-collateral)
  )
)

;; Remove collateral from position safely
(define-public (remove-collateral (amount uint))
  (let (
    (current-position (get-position tx-sender))
    (current-collateral (get collateral-amount current-position))
    (current-debt (get debt-amount current-position))
    (remaining-collateral (- current-collateral amount))
  )
    (asserts! (> amount u0) ERR-INVALID-VALUE)
    (asserts! (>= current-collateral amount) ERR-INSUFFICIENT-FUNDS)
    (try! (require-active-protocol))
    
    ;; Ensure safe collateral ratio after withdrawal
    (if (> current-debt u0)
      (asserts! (>= (/ (* remaining-collateral basis-point-scale) current-debt) 
                    safe-collateral-ratio) ERR-COLLATERAL-TOO-LOW)
      true
    )
    
    ;; Transfer collateral back to user
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update position with reduced collateral
    (map-set positions tx-sender
      (merge current-position {
        collateral-amount: remaining-collateral,
        last-update-height: block-height
      })
    )
    
    ;; Update protocol totals
    (var-set total-protected-value 
      (- (var-get total-protected-value) amount))
    
    (ok remaining-collateral)
  )
)

;; Update debt from external lending protocol (admin only)
(define-public (update-debt (user principal) (new-debt uint))
  (let (
    (user-position (get-position user))
  )
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED)
    (try! (require-active-protocol))
    (asserts! (is-different-user user) ERR-INVALID-USER)
    
    ;; Sync debt amount from external source
    (map-set positions user
      (merge user-position {
        debt-amount: new-debt,
        last-update-height: block-height
      })
    )
    
    (ok new-debt)
  )
)

;; Enable protection service for position
(define-public (enable-protection)
  (let (
    (current-position (get-position tx-sender))
    (collateral (get collateral-amount current-position))
    (fee (calculate-service-fee collateral))
  )
    (asserts! (not (get is-protected current-position)) ERR-PROTECTION-ACTIVE)
    (asserts! (> collateral u0) ERR-INSUFFICIENT-FUNDS)
    (try! (require-active-protocol))
    
    ;; Collect activation fee
    (try! (stx-transfer? fee tx-sender (as-contract tx-sender)))
    
    ;; Enable protection and record fee
    (map-set positions tx-sender
      (merge current-position {
        is-protected: true,
        fees-paid: (+ (get fees-paid current-position) fee),
        last-update-height: block-height
      })
    )
    
    ;; Add fee to emergency reserve
    (var-set emergency-reserve-balance 
      (+ (var-get emergency-reserve-balance) fee))
    
    (ok true)
  )
)

;; Disable protection service
(define-public (disable-protection)
  (let (
    (current-position (get-position tx-sender))
  )
    (asserts! (get is-protected current-position) ERR-PROTECTION-INACTIVE)
    (try! (require-active-protocol))
    
    ;; Turn off protection
    (map-set positions tx-sender
      (merge current-position {
        is-protected: false,
        last-update-height: block-height
      })
    )
    
    (ok false)
  )
)

;; Configure protection preferences
(define-public (set-protection-settings
  (auto-topup bool)
  (delegate (optional principal))
  (max-intervention uint)
  (alert-level uint)
)
  (begin
    (asserts! (and (>= alert-level liquidation-threshold)
                   (<= alert-level safe-collateral-ratio)) ERR-THRESHOLD-OUT-OF-RANGE)
    (try! (require-active-protocol))
    (asserts! (is-valid-delegate delegate) ERR-INVALID-CONTACT)
    (asserts! (<= max-intervention max-rescue-amount) ERR-INVALID-VALUE)
    
    (map-set protection-config tx-sender {
      auto-topup-enabled: auto-topup,
      emergency-delegate: delegate,
      max-intervention-amount: max-intervention,
      alert-threshold: alert-level
    })
    
    (ok true)
  )
)

;; Execute emergency rescue for at-risk position
(define-public (rescue-position (user principal) (rescue-amount uint))
  (let (
    (user-position (get-position user))
    (settings (get-protection-settings user))
    (health-ratio (unwrap! (get-health-ratio user) ERR-POSITION-MISSING))
  )
    (asserts! (get is-protected user-position) ERR-PROTECTION-INACTIVE)
    (asserts! (< health-ratio (get alert-threshold settings)) ERR-THRESHOLD-OUT-OF-RANGE)
    (asserts! (<= rescue-amount (get max-intervention-amount settings)) ERR-INVALID-VALUE)
    (asserts! (>= (var-get emergency-reserve-balance) rescue-amount) ERR-RESERVE-DEPLETED)
    (try! (require-active-protocol))
    
    ;; Deduct from emergency reserve
    (var-set emergency-reserve-balance 
      (- (var-get emergency-reserve-balance) rescue-amount))
    
    ;; Add rescue funds to position collateral
    (map-set positions user
      (merge user-position {
        collateral-amount: (+ (get collateral-amount user-position) rescue-amount),
        last-update-height: block-height
      })
    )
    
    (ok rescue-amount)
  )
)

;; Record liquidation event (admin only)
(define-public (record-liquidation
  (user principal)
  (debt-amount uint)
  (collateral-seized uint)
)
  (let (
    (event-id (var-get next-liquidation-id))
    (user-position (get-position user))
    (was-protected (get is-protected user-position))
  )
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED)
    (asserts! (is-different-user user) ERR-INVALID-USER)
    (asserts! (<= debt-amount max-rescue-amount) ERR-INVALID-VALUE)
    (asserts! (<= collateral-seized max-rescue-amount) ERR-INVALID-VALUE)
    
    ;; Store liquidation event
    (map-set liquidation-records event-id {
      user-address: user,
      debt-liquidated: debt-amount,
      collateral-seized: collateral-seized,
      block-height: block-height,
      had-protection: was-protected
    })
    
    ;; Increment event counter
    (var-set next-liquidation-id (+ event-id u1))
    
    ;; Update or clear position
    (if (>= collateral-seized (get collateral-amount user-position))
      (map-delete positions user)
      (map-set positions user
        (merge user-position {
          collateral-amount: (- (get collateral-amount user-position) collateral-seized),
          debt-amount: (if (>= debt-amount (get debt-amount user-position))
                           u0
                           (- (get debt-amount user-position) debt-amount)),
          is-protected: false,
          last-update-height: block-height
        })
      )
    )
    
    (ok event-id)
  )
)

;; Toggle protocol active state (admin only)
(define-public (toggle-protocol-state)
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED)
    (var-set is-protocol-active (not (var-get is-protocol-active)))
    (ok (var-get is-protocol-active))
  )
)

;; Withdraw from emergency reserve (admin only)
(define-public (withdraw-reserve (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED)
    (asserts! (>= (var-get emergency-reserve-balance) amount) ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set emergency-reserve-balance 
      (- (var-get emergency-reserve-balance) amount))
    
    (ok amount)
  )
)