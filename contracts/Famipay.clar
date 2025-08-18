(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ALREADY_MEMBER (err u101))
(define-constant ERR_NOT_MEMBER (err u102))
(define-constant ERR_FAMILY_NOT_FOUND (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u106))
(define-constant ERR_PROPOSAL_EXPIRED (err u107))
(define-constant ERR_ALREADY_VOTED (err u108))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u109))
(define-constant ERR_ALREADY_EXECUTED (err u110))
(define-constant ERR_RECURRING_PAYMENT_NOT_FOUND (err u111))
(define-constant ERR_RECURRING_PAYMENT_INACTIVE (err u112))
(define-constant ERR_RECURRING_PAYMENT_NOT_DUE (err u113))
(define-constant ERR_RECURRING_PAYMENT_ALREADY_ACTIVE (err u114))
(define-constant ERR_INVALID_FREQUENCY (err u115))
(define-constant ERR_BUDGET_CATEGORY_NOT_FOUND (err u116))
(define-constant ERR_BUDGET_CATEGORY_EXISTS (err u117))
(define-constant ERR_BUDGET_LIMIT_EXCEEDED (err u118))
(define-constant ERR_INVALID_BUDGET_LIMIT (err u119))
(define-constant ERR_EXPENSE_NOT_FOUND (err u120))

(define-data-var next-family-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var next-recurring-payment-id uint u1)
(define-data-var next-budget-category-id uint u1)
(define-data-var next-expense-id uint u1)

(define-map families 
  uint 
  {
    name: (string-ascii 50),
    admin: principal,
    total-balance: uint,
    member-count: uint,
    created-at: uint
  }
)

(define-map family-members 
  {family-id: uint, member: principal} 
  {
    contribution: uint,
    joined-at: uint,
    is-active: bool
  }
)

(define-map member-families 
  principal 
  uint
)

(define-map proposals 
  uint 
  {
    family-id: uint,
    proposer: principal,
    recipient: principal,
    amount: uint,
    description: (string-ascii 200),
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    created-at: uint,
    expires-at: uint,
    executed: bool
  }
)

(define-map proposal-votes 
  {proposal-id: uint, voter: principal} 
  bool
)

(define-map recurring-payments 
  uint 
  {
    family-id: uint,
    creator: principal,
    recipient: principal,
    amount: uint,
    description: (string-ascii 200),
    frequency: uint,
    next-payment-due: uint,
    last-payment-block: uint,
    total-payments-made: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map family-recurring-payments 
  {family-id: uint, payment-id: uint} 
  bool
)

(define-map budget-categories 
  uint 
  {
    family-id: uint,
    name: (string-ascii 50),
    monthly-limit: uint,
    current-month-spent: uint,
    total-spent: uint,
    created-by: principal,
    created-at: uint,
    is-active: bool
  }
)

(define-map family-budget-categories 
  {family-id: uint, category-id: uint} 
  bool
)

(define-map expenses 
  uint 
  {
    family-id: uint,
    category-id: uint,
    amount: uint,
    description: (string-ascii 200),
    spender: principal,
    proposal-id: uint,
    created-at: uint,
    month-year: uint
  }
)

(define-map category-expenses 
  {category-id: uint, expense-id: uint} 
  bool
)

(define-public (create-family (name (string-ascii 50)))
  (let 
    (
      (family-id (var-get next-family-id))
      (caller tx-sender)
    )
    (map-set families family-id 
      {
        name: name,
        admin: caller,
        total-balance: u0,
        member-count: u1,
        created-at: stacks-block-height
      }
    )
    (map-set family-members 
      {family-id: family-id, member: caller} 
      {
        contribution: u0,
        joined-at: stacks-block-height,
        is-active: true
      }
    )
    (map-set member-families caller family-id)
    (var-set next-family-id (+ family-id u1))
    (ok family-id)
  )
)

(define-public (join-family (family-id uint))
  (let 
    (
      (caller tx-sender)
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (is-none (map-get? member-families caller)) ERR_ALREADY_MEMBER)
    (map-set family-members 
      {family-id: family-id, member: caller} 
      {
        contribution: u0,
        joined-at: stacks-block-height,
        is-active: true
      }
    )
    (map-set member-families caller family-id)
    (map-set families family-id 
      (merge family-info {member-count: (+ (get member-count family-info) u1)})
    )
    (ok true)
  )
)

(define-public (contribute (amount uint))
  (let 
    (
      (caller tx-sender)
      (family-id (unwrap! (map-get? member-families caller) ERR_NOT_MEMBER))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    (map-set family-members 
      {family-id: family-id, member: caller}
      (merge member-info {contribution: (+ (get contribution member-info) amount)})
    )
    (map-set families family-id 
      (merge family-info {total-balance: (+ (get total-balance family-info) amount)})
    )
    (ok true)
  )
)

(define-public (create-remittance-proposal (recipient principal) (amount uint) (description (string-ascii 200)))
  (let 
    (
      (caller tx-sender)
      (family-id (unwrap! (map-get? member-families caller) ERR_NOT_MEMBER))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (proposal-id (var-get next-proposal-id))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount (get total-balance family-info)) ERR_INSUFFICIENT_FUNDS)
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (map-set proposals proposal-id 
      {
        family-id: family-id,
        proposer: caller,
        recipient: recipient,
        amount: amount,
        description: description,
        votes-for: u0,
        votes-against: u0,
        total-voters: u0,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height u144),
        executed: false
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let 
    (
      (caller tx-sender)
      (proposal-info (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (family-id (get family-id proposal-info))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (asserts! (< stacks-block-height (get expires-at proposal-info)) ERR_PROPOSAL_EXPIRED)
    (asserts! (is-none (map-get? proposal-votes {proposal-id: proposal-id, voter: caller})) ERR_ALREADY_VOTED)
    (map-set proposal-votes {proposal-id: proposal-id, voter: caller} vote)
    (map-set proposals proposal-id 
      (merge proposal-info 
        {
          votes-for: (if vote (+ (get votes-for proposal-info) u1) (get votes-for proposal-info)),
          votes-against: (if vote (get votes-against proposal-info) (+ (get votes-against proposal-info) u1)),
          total-voters: (+ (get total-voters proposal-info) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let 
    (
      (proposal-info (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (family-id (get family-id proposal-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (required-votes (/ (get member-count family-info) u2))
    )
    (asserts! (not (get executed proposal-info)) ERR_ALREADY_EXECUTED)
    (asserts! (>= (get votes-for proposal-info) required-votes) ERR_PROPOSAL_NOT_PASSED)
    (asserts! (>= (get total-balance family-info) (get amount proposal-info)) ERR_INSUFFICIENT_FUNDS)
    (try! (as-contract (stx-transfer? (get amount proposal-info) tx-sender (get recipient proposal-info))))
    (map-set proposals proposal-id 
      (merge proposal-info {executed: true})
    )
    (map-set families family-id 
      (merge family-info {total-balance: (- (get total-balance family-info) (get amount proposal-info))})
    )
    (ok true)
  )
)

(define-public (leave-family)
  (let 
    (
      (caller tx-sender)
      (family-id (unwrap! (map-get? member-families caller) ERR_NOT_MEMBER))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (not (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (map-set family-members 
      {family-id: family-id, member: caller}
      (merge member-info {is-active: false})
    )
    (map-delete member-families caller)
    (map-set families family-id 
      (merge family-info {member-count: (- (get member-count family-info) u1)})
    )
    (ok true)
  )
)

(define-read-only (get-family-info (family-id uint))
  (map-get? families family-id)
)

(define-read-only (get-member-info (family-id uint) (member principal))
  (map-get? family-members {family-id: family-id, member: member})
)

(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-member-family (member principal))
  (map-get? member-families member)
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? proposal-votes {proposal-id: proposal-id, voter: voter}))
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes {proposal-id: proposal-id, voter: voter})
)

(define-read-only (is-proposal-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal-info 
      (match (map-get? families (get family-id proposal-info))
        family-info 
          (>= (get votes-for proposal-info) (/ (get member-count family-info) u2))
        false
      )
    false
  )
)

(define-public (create-recurring-payment (recipient principal) (amount uint) (description (string-ascii 200)) (frequency uint))
  (let 
    (
      (caller tx-sender)
      (family-id (unwrap! (map-get? member-families caller) ERR_NOT_MEMBER))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (payment-id (var-get next-recurring-payment-id))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> frequency u0) ERR_INVALID_FREQUENCY)
    (asserts! (<= frequency u1440) ERR_INVALID_FREQUENCY)
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (map-set recurring-payments payment-id 
      {
        family-id: family-id,
        creator: caller,
        recipient: recipient,
        amount: amount,
        description: description,
        frequency: frequency,
        next-payment-due: (+ stacks-block-height frequency),
        last-payment-block: u0,
        total-payments-made: u0,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    (map-set family-recurring-payments {family-id: family-id, payment-id: payment-id} true)
    (var-set next-recurring-payment-id (+ payment-id u1))
    (ok payment-id)
  )
)

(define-public (execute-recurring-payment (payment-id uint))
  (let 
    (
      (payment-info (unwrap! (map-get? recurring-payments payment-id) ERR_RECURRING_PAYMENT_NOT_FOUND))
      (family-id (get family-id payment-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (get is-active payment-info) ERR_RECURRING_PAYMENT_INACTIVE)
    (asserts! (>= stacks-block-height (get next-payment-due payment-info)) ERR_RECURRING_PAYMENT_NOT_DUE)
    (asserts! (>= (get total-balance family-info) (get amount payment-info)) ERR_INSUFFICIENT_FUNDS)
    (try! (as-contract (stx-transfer? (get amount payment-info) tx-sender (get recipient payment-info))))
    (map-set recurring-payments payment-id 
      (merge payment-info 
        {
          next-payment-due: (+ stacks-block-height (get frequency payment-info)),
          last-payment-block: stacks-block-height,
          total-payments-made: (+ (get total-payments-made payment-info) u1)
        }
      )
    )
    (map-set families family-id 
      (merge family-info {total-balance: (- (get total-balance family-info) (get amount payment-info))})
    )
    (ok true)
  )
)

(define-public (cancel-recurring-payment (payment-id uint))
  (let 
    (
      (caller tx-sender)
      (payment-info (unwrap! (map-get? recurring-payments payment-id) ERR_RECURRING_PAYMENT_NOT_FOUND))
      (family-id (get family-id payment-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (or (is-eq caller (get creator payment-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (asserts! (get is-active payment-info) ERR_RECURRING_PAYMENT_INACTIVE)
    (map-set recurring-payments payment-id 
      (merge payment-info {is-active: false})
    )
    (ok true)
  )
)

(define-public (reactivate-recurring-payment (payment-id uint))
  (let 
    (
      (caller tx-sender)
      (payment-info (unwrap! (map-get? recurring-payments payment-id) ERR_RECURRING_PAYMENT_NOT_FOUND))
      (family-id (get family-id payment-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (or (is-eq caller (get creator payment-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (asserts! (not (get is-active payment-info)) ERR_RECURRING_PAYMENT_ALREADY_ACTIVE)
    (map-set recurring-payments payment-id 
      (merge payment-info 
        {
          is-active: true,
          next-payment-due: (+ stacks-block-height (get frequency payment-info))
        }
      )
    )
    (ok true)
  )
)

(define-public (update-recurring-payment-amount (payment-id uint) (new-amount uint))
  (let 
    (
      (caller tx-sender)
      (payment-info (unwrap! (map-get? recurring-payments payment-id) ERR_RECURRING_PAYMENT_NOT_FOUND))
      (family-id (get family-id payment-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (or (is-eq caller (get creator payment-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (asserts! (> new-amount u0) ERR_INVALID_AMOUNT)
    (map-set recurring-payments payment-id 
      (merge payment-info {amount: new-amount})
    )
    (ok true)
  )
)

(define-public (update-recurring-payment-frequency (payment-id uint) (new-frequency uint))
  (let 
    (
      (caller tx-sender)
      (payment-info (unwrap! (map-get? recurring-payments payment-id) ERR_RECURRING_PAYMENT_NOT_FOUND))
      (family-id (get family-id payment-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (or (is-eq caller (get creator payment-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (asserts! (> new-frequency u0) ERR_INVALID_FREQUENCY)
    (asserts! (<= new-frequency u1440) ERR_INVALID_FREQUENCY)
    (map-set recurring-payments payment-id 
      (merge payment-info 
        {
          frequency: new-frequency,
          next-payment-due: (+ stacks-block-height new-frequency)
        }
      )
    )
    (ok true)
  )
)

(define-read-only (get-recurring-payment-info (payment-id uint))
  (map-get? recurring-payments payment-id)
)

(define-read-only (is-recurring-payment-due (payment-id uint))
  (match (map-get? recurring-payments payment-id)
    payment-info 
      (and 
        (get is-active payment-info)
        (>= stacks-block-height (get next-payment-due payment-info))
      )
    false
  )
)

(define-read-only (get-family-recurring-payments (family-id uint))
  (map-get? family-recurring-payments {family-id: family-id, payment-id: u1})
)

(define-read-only (calculate-next-payment-amount (payment-id uint))
  (match (map-get? recurring-payments payment-id)
    payment-info 
      (some (get amount payment-info))
    none
  )
)

(define-read-only (get-recurring-payment-status (payment-id uint))
  (match (map-get? recurring-payments payment-id)
    payment-info 
      (some 
        {
          is-active: (get is-active payment-info),
          is-due: (>= stacks-block-height (get next-payment-due payment-info)),
          blocks-until-due: (if (>= stacks-block-height (get next-payment-due payment-info)) 
                               u0 
                               (- (get next-payment-due payment-info) stacks-block-height))
        }
      )
    none
  )
)

(define-private (get-current-month-year)
  (/ stacks-block-height u4320)
)

(define-public (create-budget-category (name (string-ascii 50)) (monthly-limit uint))
  (let 
    (
      (caller tx-sender)
      (family-id (unwrap! (map-get? member-families caller) ERR_NOT_MEMBER))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (category-id (var-get next-budget-category-id))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (asserts! (> monthly-limit u0) ERR_INVALID_BUDGET_LIMIT)
    (map-set budget-categories category-id 
      {
        family-id: family-id,
        name: name,
        monthly-limit: monthly-limit,
        current-month-spent: u0,
        total-spent: u0,
        created-by: caller,
        created-at: stacks-block-height,
        is-active: true
      }
    )
    (map-set family-budget-categories {family-id: family-id, category-id: category-id} true)
    (var-set next-budget-category-id (+ category-id u1))
    (ok category-id)
  )
)

(define-public (update-budget-category-limit (category-id uint) (new-limit uint))
  (let 
    (
      (caller tx-sender)
      (category-info (unwrap! (map-get? budget-categories category-id) ERR_BUDGET_CATEGORY_NOT_FOUND))
      (family-id (get family-id category-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (asserts! (get is-active category-info) ERR_BUDGET_CATEGORY_NOT_FOUND)
    (asserts! (> new-limit u0) ERR_INVALID_BUDGET_LIMIT)
    (asserts! (or (is-eq caller (get created-by category-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (map-set budget-categories category-id 
      (merge category-info {monthly-limit: new-limit})
    )
    (ok true)
  )
)

(define-public (deactivate-budget-category (category-id uint))
  (let 
    (
      (caller tx-sender)
      (category-info (unwrap! (map-get? budget-categories category-id) ERR_BUDGET_CATEGORY_NOT_FOUND))
      (family-id (get family-id category-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
    )
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (asserts! (get is-active category-info) ERR_BUDGET_CATEGORY_NOT_FOUND)
    (asserts! (or (is-eq caller (get created-by category-info)) (is-eq caller (get admin family-info))) ERR_UNAUTHORIZED)
    (map-set budget-categories category-id 
      (merge category-info {is-active: false})
    )
    (ok true)
  )
)

(define-public (create-expense (category-id uint) (amount uint) (description (string-ascii 200)) (proposal-id uint))
  (let 
    (
      (caller tx-sender)
      (category-info (unwrap! (map-get? budget-categories category-id) ERR_BUDGET_CATEGORY_NOT_FOUND))
      (family-id (get family-id category-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
      (member-info (unwrap! (map-get? family-members {family-id: family-id, member: caller}) ERR_NOT_MEMBER))
      (expense-id (var-get next-expense-id))
      (current-month (get-current-month-year))
      (proposal-info (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (get is-active member-info) ERR_NOT_MEMBER)
    (asserts! (get is-active category-info) ERR_BUDGET_CATEGORY_NOT_FOUND)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-eq family-id (get family-id proposal-info)) ERR_PROPOSAL_NOT_FOUND)
    (asserts! (get executed proposal-info) ERR_PROPOSAL_NOT_PASSED)
    (let 
      (
        (new-month-spent (+ (get current-month-spent category-info) amount))
        (new-total-spent (+ (get total-spent category-info) amount))
      )
      (asserts! (<= new-month-spent (get monthly-limit category-info)) ERR_BUDGET_LIMIT_EXCEEDED)
      (map-set expenses expense-id 
        {
          family-id: family-id,
          category-id: category-id,
          amount: amount,
          description: description,
          spender: caller,
          proposal-id: proposal-id,
          created-at: stacks-block-height,
          month-year: current-month
        }
      )
      (map-set category-expenses {category-id: category-id, expense-id: expense-id} true)
      (map-set budget-categories category-id 
        (merge category-info 
          {
            current-month-spent: new-month-spent,
            total-spent: new-total-spent
          }
        )
      )
      (var-set next-expense-id (+ expense-id u1))
      (ok expense-id)
    )
  )
)

(define-public (reset-monthly-budget-spending (category-id uint))
  (let 
    (
      (caller tx-sender)
      (category-info (unwrap! (map-get? budget-categories category-id) ERR_BUDGET_CATEGORY_NOT_FOUND))
      (family-id (get family-id category-info))
      (family-info (unwrap! (map-get? families family-id) ERR_FAMILY_NOT_FOUND))
    )
    (asserts! (is-eq caller (get admin family-info)) ERR_UNAUTHORIZED)
    (asserts! (get is-active category-info) ERR_BUDGET_CATEGORY_NOT_FOUND)
    (map-set budget-categories category-id 
      (merge category-info {current-month-spent: u0})
    )
    (ok true)
  )
)

(define-read-only (get-budget-category-info (category-id uint))
  (map-get? budget-categories category-id)
)

(define-read-only (get-expense-info (expense-id uint))
  (map-get? expenses expense-id)
)

(define-read-only (get-family-budget-categories (family-id uint))
  (map-get? family-budget-categories {family-id: family-id, category-id: u1})
)

(define-read-only (calculate-budget-remaining (category-id uint))
  (match (map-get? budget-categories category-id)
    category-info 
      (some (- (get monthly-limit category-info) (get current-month-spent category-info)))
    none
  )
)

(define-read-only (is-budget-limit-exceeded (category-id uint) (additional-amount uint))
  (match (map-get? budget-categories category-id)
    category-info 
      (> (+ (get current-month-spent category-info) additional-amount) (get monthly-limit category-info))
    true
  )
)

(define-read-only (get-budget-utilization-percentage (category-id uint))
  (match (map-get? budget-categories category-id)
    category-info 
      (let 
        (
          (monthly-limit (get monthly-limit category-info))
          (current-spent (get current-month-spent category-info))
        )
        (if (> monthly-limit u0)
          (some (/ (* current-spent u100) monthly-limit))
          none
        )
      )
    none
  )
)

(define-read-only (get-family-total-budget (family-id uint))
  (some u0)
)

(define-read-only (get-family-budget-summary (family-id uint))
  (match (map-get? families family-id)
    family-info 
      (some 
        {
          total-balance: (get total-balance family-info),
          member-count: (get member-count family-info),
          family-name: (get name family-info)
        }
      )
    none
  )
)
