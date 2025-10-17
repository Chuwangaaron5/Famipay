;; Family Payment System Smart Contract
;; A comprehensive system for managing family finances with allowances, budgets, and approval workflows

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_INVALID_PARAMS (err u105))
(define-constant ERR_PENDING_REQUEST (err u106))

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Data structures
(define-map family-members 
    { member: principal }
    {
        role: (string-ascii 20),
        monthly-allowance: uint,
        current-balance: uint,
        is-active: bool,
        joined-at: uint
    }
)

(define-map family-budgets
    { category: (string-ascii 50) }
    {
        total-allocated: uint,
        spent-amount: uint,
        manager: principal,
        is-active: bool
    }
)

(define-map payment-requests
    { request-id: uint }
    {
        requester: principal,
        amount: uint,
        category: (string-ascii 50),
        description: (string-ascii 200),
        status: (string-ascii 20),
        created-at: uint,
        approver: (optional principal)
    }
)

(define-map recurring-payments
    { payment-id: uint }
    {
        payer: principal,
        recipient: principal,
        amount: uint,
        frequency: uint, ;; in blocks
        next-payment: uint,
        is-active: bool,
        description: (string-ascii 100)
    }
)

;; Data variables
(define-data-var next-request-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var family-vault uint u0)
(define-data-var emergency-fund uint u0)

;; Family management functions

(define-public (add-family-member 
    (member principal) 
    (role (string-ascii 20)) 
    (monthly-allowance uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> monthly-allowance u0) ERR_INVALID_AMOUNT)
        (asserts! (is-none (map-get? family-members {member: member})) ERR_ALREADY_EXISTS)
        
        (map-set family-members 
            {member: member}
            {
                role: role,
                monthly-allowance: monthly-allowance,
                current-balance: u0,
                is-active: true,
                joined-at: stacks-block-height
            }
        )
        (ok true)
    )
)

(define-public (update-member-allowance (member principal) (new-allowance uint))
    (let ((member-data (unwrap! (map-get? family-members {member: member}) ERR_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> new-allowance u0) ERR_INVALID_AMOUNT)
        
        (map-set family-members
            {member: member}
            (merge member-data {monthly-allowance: new-allowance})
        )
        (ok true)
    )
)

(define-public (deactivate-member (member principal))
    (let ((member-data (unwrap! (map-get? family-members {member: member}) ERR_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (map-set family-members
            {member: member}
            (merge member-data {is-active: false})
        )
        (ok true)
    )
)

;; Budget management functions

(define-public (create-budget 
    (category (string-ascii 50)) 
    (total-allocated uint) 
    (manager principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> total-allocated u0) ERR_INVALID_AMOUNT)
        (asserts! (is-some (map-get? family-members {member: manager})) ERR_NOT_FOUND)
        (asserts! (is-none (map-get? family-budgets {category: category})) ERR_ALREADY_EXISTS)
        
        (map-set family-budgets
            {category: category}
            {
                total-allocated: total-allocated,
                spent-amount: u0,
                manager: manager,
                is-active: true
            }
        )
        (ok true)
    )
)

(define-public (update-budget-allocation (category (string-ascii 50)) (new-allocation uint))
    (let ((budget-data (unwrap! (map-get? family-budgets {category: category}) ERR_NOT_FOUND)))
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER) 
                     (is-eq tx-sender (get manager budget-data))) ERR_UNAUTHORIZED)
        (asserts! (>= new-allocation (get spent-amount budget-data)) ERR_INVALID_AMOUNT)
        
        (map-set family-budgets
            {category: category}
            (merge budget-data {total-allocated: new-allocation})
        )
        (ok true)
    )
)

;; Payment request system

(define-public (create-payment-request 
    (amount uint) 
    (category (string-ascii 50)) 
    (description (string-ascii 200)))
    (let ((request-id (var-get next-request-id)))
        (asserts! (is-some (map-get? family-members {member: tx-sender})) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (map-set payment-requests
            {request-id: request-id}
            {
                requester: tx-sender,
                amount: amount,
                category: category,
                description: description,
                status: "pending",
                created-at: stacks-block-height,
                approver: none
            }
        )
        (var-set next-request-id (+ request-id u1))
        (ok request-id)
    )
)

(define-public (approve-payment-request (request-id uint))
    (let ((request-data (unwrap! (map-get? payment-requests {request-id: request-id}) ERR_NOT_FOUND))
          (budget-data (map-get? family-budgets {category: (get category request-data)}))
          (requester-data (unwrap! (map-get? family-members {member: (get requester request-data)}) ERR_NOT_FOUND)))
        
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status request-data) "pending") ERR_INVALID_PARAMS)
        (asserts! (<= (get amount request-data) (var-get family-vault)) ERR_INSUFFICIENT_FUNDS)
        
        ;; Check budget if exists
        (match budget-data
            budget
            (asserts! (<= (+ (get spent-amount budget) (get amount request-data)) 
                         (get total-allocated budget)) ERR_INSUFFICIENT_FUNDS)
            true
        )
        
        ;; Update request status
        (map-set payment-requests
            {request-id: request-id}
            (merge request-data 
                   {status: "approved", approver: (some tx-sender)})
        )
        
        ;; Update budget if exists
        (match budget-data
            budget
            (map-set family-budgets
                {category: (get category request-data)}
                (merge budget {spent-amount: (+ (get spent-amount budget) 
                                              (get amount request-data))}))
            true
        )
        
        ;; Update member balance
        (map-set family-members
            {member: (get requester request-data)}
            (merge requester-data 
                   {current-balance: (+ (get current-balance requester-data) 
                                      (get amount request-data))})
        )
        
        ;; Update family vault
        (var-set family-vault (- (var-get family-vault) (get amount request-data)))
        (ok true)
    )
)

(define-public (reject-payment-request (request-id uint))
    (let ((request-data (unwrap! (map-get? payment-requests {request-id: request-id}) ERR_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status request-data) "pending") ERR_INVALID_PARAMS)
        
        (map-set payment-requests
            {request-id: request-id}
            (merge request-data 
                   {status: "rejected", approver: (some tx-sender)})
        )
        (ok true)
    )
)

;; Recurring payment system

(define-public (setup-recurring-payment
    (recipient principal)
    (amount uint)
    (frequency uint)
    (description (string-ascii 100)))
    (let ((payment-id (var-get next-payment-id))
          (member-data (unwrap! (map-get? family-members {member: tx-sender}) ERR_UNAUTHORIZED)))
        
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (> frequency u0) ERR_INVALID_PARAMS)
        (asserts! (is-some (map-get? family-members {member: recipient})) ERR_NOT_FOUND)
        (asserts! (>= (get current-balance member-data) amount) ERR_INSUFFICIENT_FUNDS)
        
        (map-set recurring-payments
            {payment-id: payment-id}
            {
                payer: tx-sender,
                recipient: recipient,
                amount: amount,
                frequency: frequency,
                next-payment: (+ stacks-block-height frequency),
                is-active: true,
                description: description
            }
        )
        (var-set next-payment-id (+ payment-id u1))
        (ok payment-id)
    )
)

(define-public (execute-recurring-payment (payment-id uint))
    (let ((payment-data (unwrap! (map-get? recurring-payments {payment-id: payment-id}) ERR_NOT_FOUND))
          (payer-data (unwrap! (map-get? family-members {member: (get payer payment-data)}) ERR_NOT_FOUND))
          (recipient-data (unwrap! (map-get? family-members {member: (get recipient payment-data)}) ERR_NOT_FOUND)))
        
        (asserts! (get is-active payment-data) ERR_INVALID_PARAMS)
        (asserts! (>= stacks-block-height (get next-payment payment-data)) ERR_INVALID_PARAMS)
        (asserts! (>= (get current-balance payer-data) (get amount payment-data)) ERR_INSUFFICIENT_FUNDS)
        
        ;; Update payer balance
        (map-set family-members
            {member: (get payer payment-data)}
            (merge payer-data 
                   {current-balance: (- (get current-balance payer-data) 
                                      (get amount payment-data))})
        )
        
        ;; Update recipient balance
        (map-set family-members
            {member: (get recipient payment-data)}
            (merge recipient-data 
                   {current-balance: (+ (get current-balance recipient-data) 
                                      (get amount payment-data))})
        )
        
        ;; Update next payment date
        (map-set recurring-payments
            {payment-id: payment-id}
            (merge payment-data 
                   {next-payment: (+ stacks-block-height (get frequency payment-data))})
        )
        (ok true)
    )
)

;; Family vault management

(define-public (deposit-to-vault (amount uint))
    (begin
        (asserts! (is-some (map-get? family-members {member: tx-sender})) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (var-set family-vault (+ (var-get family-vault) amount))
        (ok true)
    )
)

(define-public (monthly-allowance-distribution)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        ;; This would iterate through all family members and add their monthly allowances
        ;; For simplicity, this is a placeholder that would need iteration logic
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-family-member (member principal))
    (map-get? family-members {member: member})
)

(define-read-only (get-budget (category (string-ascii 50)))
    (map-get? family-budgets {category: category})
)

(define-read-only (get-payment-request (request-id uint))
    (map-get? payment-requests {request-id: request-id})
)

(define-read-only (get-recurring-payment (payment-id uint))
    (map-get? recurring-payments {payment-id: payment-id})
)

(define-read-only (get-family-vault-balance)
    (var-get family-vault)
)

(define-read-only (get-emergency-fund-balance)
    (var-get emergency-fund)
)

(define-read-only (get-next-request-id)
    (var-get next-request-id)
)

(define-read-only (get-contract-owner)
    CONTRACT_OWNER
)

