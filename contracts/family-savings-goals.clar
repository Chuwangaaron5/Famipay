;; Family Savings Goals Contract

(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-GOAL-NOT-FOUND (err u301))
(define-constant ERR-INVALID-AMOUNT (err u302))

(define-data-var next-goal-id uint u1)

(define-map savings-goals uint { title: (string-ascii 100), target-amount: uint, current-amount: uint, family-id: uint })

(define-read-only (get-savings-goal (goal-id uint))
    (map-get? savings-goals goal-id)
)

(define-public (create-savings-goal (family-id uint) (title (string-ascii 100)) (target-amount uint))
    (let ((goal-id (var-get next-goal-id)))
        (asserts! (> target-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (is-some (contract-call? .Famipay get-member-info family-id tx-sender)) ERR-UNAUTHORIZED)
        (map-set savings-goals goal-id { title: title, target-amount: target-amount, current-amount: u0, family-id: family-id })
        (var-set next-goal-id (+ goal-id u1))
        (ok goal-id)
    )
)

(define-public (contribute-to-goal (goal-id uint) (amount uint))
    (let ((goal-data (unwrap! (map-get? savings-goals goal-id) ERR-GOAL-NOT-FOUND)))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (is-some (contract-call? .Famipay get-member-info (get family-id goal-data) tx-sender)) ERR-UNAUTHORIZED)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (map-set savings-goals goal-id (merge goal-data { current-amount: (+ (get current-amount goal-data) amount) }))
        (ok true)
    )
)
