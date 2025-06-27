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

(define-data-var next-family-id uint u1)
(define-data-var next-proposal-id uint u1)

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
