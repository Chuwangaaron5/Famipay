;; Family Investment Pool Contract
;; Allows families to create collective investment pools with member-weighted returns

(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_POOL_NOT_FOUND (err u201))
(define-constant ERR_INSUFFICIENT_FUNDS (err u202))
(define-constant ERR_INVALID_AMOUNT (err u203))
(define-constant ERR_POOL_ALREADY_EXISTS (err u204))
(define-constant ERR_NOT_POOL_MEMBER (err u205))
(define-constant ERR_POOL_INACTIVE (err u206))
(define-constant ERR_MINIMUM_NOT_MET (err u207))
(define-constant ERR_ALREADY_INVESTED (err u208))
(define-constant ERR_POOL_LOCKED (err u209))
(define-constant ERR_WITHDRAWAL_NOT_ALLOWED (err u210))
(define-constant ERR_INVALID_DURATION (err u211))
(define-constant ERR_POOL_NOT_MATURED (err u212))
(define-constant ERR_YIELD_ALREADY_DISTRIBUTED (err u213))

(define-data-var next-pool-id uint u1)
(define-data-var contract-balance uint u0)

;; Investment pools data structure
(define-map investment-pools 
  uint 
  {
    family-id: uint,
    name: (string-ascii 50),
    creator: principal,
    target-amount: uint,
    current-amount: uint,
    minimum-contribution: uint,
    investment-duration: uint,
    annual-yield-rate: uint,
    created-at: uint,
    maturity-date: uint,
    is-active: bool,
    is-locked: bool,
    yield-distributed: bool,
    total-members: uint
  }
)

;; Member investments in pools
(define-map pool-investments 
  {pool-id: uint, investor: principal} 
  {
    amount-invested: uint,
    investment-date: uint,
    yield-earned: uint,
    withdrawn: bool
  }
)

;; Pool member tracking
(define-map pool-members 
  {pool-id: uint, member: principal} 
  bool
)

;; Family pool tracking
(define-map family-pools 
  {family-id: uint, pool-id: uint} 
  bool
)

;; Yield calculation tracking
(define-map pool-yields 
  uint 
  {
    total-yield-generated: uint,
    yield-per-token: uint,
    distribution-date: uint
  }
)

;; Investment performance metrics
(define-map pool-performance 
  uint 
  {
    roi-percentage: uint,
    total-profit: uint,
    member-satisfaction-score: uint,
    risk-level: uint
  }
)

;; Create a new investment pool
(define-public (create-investment-pool 
    (family-id uint) 
    (name (string-ascii 50)) 
    (target-amount uint) 
    (minimum-contribution uint) 
    (investment-duration uint) 
    (annual-yield-rate uint))
  (let 
    (
      (caller tx-sender)
      (pool-id (var-get next-pool-id))
      (maturity-date (+ stacks-block-height investment-duration))
    )
    (asserts! (> target-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> minimum-contribution u0) ERR_INVALID_AMOUNT)
    (asserts! (> investment-duration u144) ERR_INVALID_DURATION)
    (asserts! (<= investment-duration u52560) ERR_INVALID_DURATION)
    (asserts! (<= annual-yield-rate u50) ERR_INVALID_AMOUNT)
    
    (map-set investment-pools pool-id 
      {
        family-id: family-id,
        name: name,
        creator: caller,
        target-amount: target-amount,
        current-amount: u0,
        minimum-contribution: minimum-contribution,
        investment-duration: investment-duration,
        annual-yield-rate: annual-yield-rate,
        created-at: stacks-block-height,
        maturity-date: maturity-date,
        is-active: true,
        is-locked: false,
        yield-distributed: false,
        total-members: u0
      }
    )
    
    (map-set family-pools {family-id: family-id, pool-id: pool-id} true)
    (map-set pool-performance pool-id 
      {
        roi-percentage: u0,
        total-profit: u0,
        member-satisfaction-score: u0,
        risk-level: u3
      }
    )
    
    (var-set next-pool-id (+ pool-id u1))
    (ok pool-id)
  )
)

;; Invest in a pool
(define-public (invest-in-pool (pool-id uint) (amount uint))
  (let 
    (
      (caller tx-sender)
      (pool-info (unwrap! (map-get? investment-pools pool-id) ERR_POOL_NOT_FOUND))
      (existing-investment (map-get? pool-investments {pool-id: pool-id, investor: caller}))
    )
    (asserts! (get is-active pool-info) ERR_POOL_INACTIVE)
    (asserts! (not (get is-locked pool-info)) ERR_POOL_LOCKED)
    (asserts! (>= amount (get minimum-contribution pool-info)) ERR_MINIMUM_NOT_MET)
    (asserts! (is-none existing-investment) ERR_ALREADY_INVESTED)
    (asserts! (<= (+ (get current-amount pool-info) amount) (get target-amount pool-info)) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    
    ;; Record investment
    (map-set pool-investments {pool-id: pool-id, investor: caller} 
      {
        amount-invested: amount,
        investment-date: stacks-block-height,
        yield-earned: u0,
        withdrawn: false
      }
    )
    
    ;; Update pool
    (map-set investment-pools pool-id 
      (merge pool-info 
        {
          current-amount: (+ (get current-amount pool-info) amount),
          total-members: (+ (get total-members pool-info) u1)
        }
      )
    )
    
    (map-set pool-members {pool-id: pool-id, member: caller} true)
    (var-set contract-balance (+ (var-get contract-balance) amount))
    
    (ok true)
  )
)

;; Lock pool when target is reached
(define-public (lock-pool (pool-id uint))
  (let 
    (
      (caller tx-sender)
      (pool-info (unwrap! (map-get? investment-pools pool-id) ERR_POOL_NOT_FOUND))
    )
    (asserts! (is-eq caller (get creator pool-info)) ERR_UNAUTHORIZED)
    (asserts! (get is-active pool-info) ERR_POOL_INACTIVE)
    (asserts! (>= (get current-amount pool-info) (get target-amount pool-info)) ERR_MINIMUM_NOT_MET)
    
    (map-set investment-pools pool-id 
      (merge pool-info {is-locked: true})
    )
    
    (ok true)
  )
)

;; Simulate yield generation and distribution
(define-public (distribute-yield (pool-id uint))
  (let 
    (
      (caller tx-sender)
      (pool-info (unwrap! (map-get? investment-pools pool-id) ERR_POOL_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq caller (get creator pool-info)) ERR_UNAUTHORIZED)
    (asserts! (get is-locked pool-info) ERR_POOL_NOT_MATURED)
    (asserts! (>= current-block (get maturity-date pool-info)) ERR_POOL_NOT_MATURED)
    (asserts! (not (get yield-distributed pool-info)) ERR_YIELD_ALREADY_DISTRIBUTED)
    
    (let 
      (
        (principal-amount (get current-amount pool-info))
        (yield-rate (get annual-yield-rate pool-info))
        (blocks-invested (- current-block (get created-at pool-info)))
        (yield-generated (/ (* (* principal-amount yield-rate) blocks-invested) (* u100 u52560)))
        (yield-per-token (/ yield-generated principal-amount))
      )
      
      ;; Record yield distribution
      (map-set pool-yields pool-id 
        {
          total-yield-generated: yield-generated,
          yield-per-token: yield-per-token,
          distribution-date: current-block
        }
      )
      
      ;; Update pool status
      (map-set investment-pools pool-id 
        (merge pool-info {yield-distributed: true})
      )
      
      ;; Update performance metrics
      (let 
        (
          (roi-percentage (/ (* yield-generated u100) principal-amount))
        )
        (map-set pool-performance pool-id 
          {
            roi-percentage: roi-percentage,
            total-profit: yield-generated,
            member-satisfaction-score: (if (> roi-percentage u5) u8 u5),
            risk-level: u2
          }
        )
      )
      
      (ok yield-generated)
    )
  )
)

;; Withdraw investment with yield
(define-public (withdraw-investment (pool-id uint))
  (let 
    (
      (caller tx-sender)
      (pool-info (unwrap! (map-get? investment-pools pool-id) ERR_POOL_NOT_FOUND))
      (investment-info (unwrap! (map-get? pool-investments {pool-id: pool-id, investor: caller}) ERR_NOT_POOL_MEMBER))
      (yield-info (map-get? pool-yields pool-id))
    )
    (asserts! (get yield-distributed pool-info) ERR_YIELD_ALREADY_DISTRIBUTED)
    (asserts! (not (get withdrawn investment-info)) ERR_WITHDRAWAL_NOT_ALLOWED)
    (asserts! (>= stacks-block-height (get maturity-date pool-info)) ERR_POOL_NOT_MATURED)
    
    (let 
      (
        (principal-amount (get amount-invested investment-info))
        (yield-earned (match yield-info 
          yield-data (* principal-amount (get yield-per-token yield-data))
          u0))
        (total-withdrawal (+ principal-amount yield-earned))
      )
      
      ;; Transfer funds back to investor
      (try! (as-contract (stx-transfer? total-withdrawal tx-sender caller)))
      
      ;; Update investment record
      (map-set pool-investments {pool-id: pool-id, investor: caller} 
        (merge investment-info 
          {
            yield-earned: yield-earned,
            withdrawn: true
          }
        )
      )
      
      (var-set contract-balance (- (var-get contract-balance) total-withdrawal))
      (ok total-withdrawal)
    )
  )
)

;; Emergency withdrawal before maturity (with penalty)
(define-public (emergency-withdraw (pool-id uint))
  (let 
    (
      (caller tx-sender)
      (pool-info (unwrap! (map-get? investment-pools pool-id) ERR_POOL_NOT_FOUND))
      (investment-info (unwrap! (map-get? pool-investments {pool-id: pool-id, investor: caller}) ERR_NOT_POOL_MEMBER))
    )
    (asserts! (get is-active pool-info) ERR_POOL_INACTIVE)
    (asserts! (not (get withdrawn investment-info)) ERR_WITHDRAWAL_NOT_ALLOWED)
    (asserts! (< stacks-block-height (get maturity-date pool-info)) ERR_POOL_NOT_MATURED)
    
    (let 
      (
        (principal-amount (get amount-invested investment-info))
        (penalty-rate u10) ;; 10% penalty
        (penalty-amount (/ (* principal-amount penalty-rate) u100))
        (withdrawal-amount (- principal-amount penalty-amount))
      )
      
      ;; Transfer reduced amount
      (try! (as-contract (stx-transfer? withdrawal-amount tx-sender caller)))
      
      ;; Update records
      (map-set pool-investments {pool-id: pool-id, investor: caller} 
        (merge investment-info {withdrawn: true})
      )
      
      ;; Update pool current amount
      (map-set investment-pools pool-id 
        (merge pool-info 
          {
            current-amount: (- (get current-amount pool-info) principal-amount),
            total-members: (- (get total-members pool-info) u1)
          }
        )
      )
      
      (var-set contract-balance (- (var-get contract-balance) withdrawal-amount))
      (ok withdrawal-amount)
    )
  )
)

;; Calculate potential returns for an investment
(define-read-only (calculate-potential-returns (pool-id uint) (investment-amount uint))
  (match (map-get? investment-pools pool-id)
    pool-info 
      (let 
        (
          (yield-rate (get annual-yield-rate pool-info))
          (duration (get investment-duration pool-info))
          (annual-blocks u52560)
          (time-factor (/ duration annual-blocks))
          (potential-yield (/ (* (* investment-amount yield-rate) time-factor) u100))
        )
        (some 
          {
            principal: investment-amount,
            estimated-yield: potential-yield,
            total-return: (+ investment-amount potential-yield),
            roi-percentage: (/ (* potential-yield u100) investment-amount)
          }
        )
      )
    none
  )
)

;; Get pool information
(define-read-only (get-pool-info (pool-id uint))
  (map-get? investment-pools pool-id)
)

;; Get investment information
(define-read-only (get-investment-info (pool-id uint) (investor principal))
  (map-get? pool-investments {pool-id: pool-id, investor: investor})
)

;; Get pool performance metrics
(define-read-only (get-pool-performance (pool-id uint))
  (map-get? pool-performance pool-id)
)

;; Get pool yield information
(define-read-only (get-pool-yields (pool-id uint))
  (map-get? pool-yields pool-id)
)

;; Check if user is pool member
(define-read-only (is-pool-member (pool-id uint) (member principal))
  (is-some (map-get? pool-members {pool-id: pool-id, member: member}))
)

;; Get pool utilization percentage
(define-read-only (get-pool-utilization (pool-id uint))
  (match (map-get? investment-pools pool-id)
    pool-info 
      (let 
        (
          (current (get current-amount pool-info))
          (target (get target-amount pool-info))
        )
        (if (> target u0)
          (some (/ (* current u100) target))
          none
        )
      )
    none
  )
)

;; Get time remaining until maturity
(define-read-only (get-time-to-maturity (pool-id uint))
  (match (map-get? investment-pools pool-id)
    pool-info 
      (let 
        (
          (maturity (get maturity-date pool-info))
          (current stacks-block-height)
        )
        (if (> maturity current)
          (some (- maturity current))
          (some u0)
        )
      )
    none
  )
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

;; Get total active pools count
(define-read-only (get-total-active-pools)
  (- (var-get next-pool-id) u1)
)

;; Check if pool is ready for yield distribution
(define-read-only (is-pool-ready-for-distribution (pool-id uint))
  (match (map-get? investment-pools pool-id)
    pool-info 
      (and 
        (get is-locked pool-info)
        (>= stacks-block-height (get maturity-date pool-info))
        (not (get yield-distributed pool-info))
      )
    false
  )
)
