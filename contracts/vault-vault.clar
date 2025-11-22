;; title: vault-vault
;; version: 1.0.0
;; summary: Secure vault for holding and releasing assets with privacy and verifiability
;; description: Smart contract suite for vault management focusing on user privacy, verifiability, and low-friction UX

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-VAULT-NOT-FOUND (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-VAULT-LOCKED (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-ALREADY-EXISTS (err u105))
(define-constant ERR-NOT-BENEFICIARY (err u106))
(define-constant ERR-TIME-LOCK-ACTIVE (err u107))
(define-constant ERR-VAULT-INACTIVE (err u108))
(define-constant ERR-INVALID-UNLOCK-HEIGHT (err u109))
(define-constant MIN-LOCK-PERIOD u144) ;; ~24 hours in blocks

;; Data Variables
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var total-vaults uint u0)
(define-data-var total-deposits uint u0)
(define-data-var emergency-pause bool false)

;; Data Maps
(define-map vaults
  {vault-id: uint}
  {
    owner: principal,
    beneficiary: principal,
    balance: uint,
    unlock-height: uint,
    created-at: uint,
    active: bool,
    total-deposited: uint,
    total-withdrawn: uint
  }
)

(define-map user-vaults
  {user: principal}
  {vault-ids: (list 100 uint), count: uint}
)

(define-map vault-metadata
  {vault-id: uint}
  {
    name: (string-ascii 64),
    description: (string-ascii 256)
  }
)

(define-map vault-history
  {vault-id: uint, index: uint}
  {
    action: (string-ascii 32),
    amount: uint,
    actor: principal,
    height: uint
  }
)

(define-map vault-approvals
  {vault-id: uint, approver: principal}
  bool
)

;; Private Functions

(define-private (is-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

(define-private (is-vault-owner (vault-id uint) (caller principal))
  (match (map-get? vaults {vault-id: vault-id})
    vault-data (is-eq (get owner vault-data) caller)
    false
  )
)

(define-private (is-vault-beneficiary (vault-id uint) (caller principal))
  (match (map-get? vaults {vault-id: vault-id})
    vault-data (is-eq (get beneficiary vault-data) caller)
    false
  )
)

(define-private (is-unlocked (vault-id uint))
  (match (map-get? vaults {vault-id: vault-id})
    vault-data (>= stacks-block-height (get unlock-height vault-data))
    false
  )
)

(define-private (add-vault-to-user (user principal) (vault-id uint))
  (let
    (
      (user-data (default-to {vault-ids: (list), count: u0} (map-get? user-vaults {user: user})))
      (current-vaults (get vault-ids user-data))
    )
    (map-set user-vaults
      {user: user}
      {
        vault-ids: (unwrap-panic (as-max-len? (append current-vaults vault-id) u100)),
        count: (+ (get count user-data) u1)
      }
    )
  )
)

(define-private (record-history (vault-id uint) (action (string-ascii 32)) (amount uint) (actor principal))
  (let
    (
      (vault-data (unwrap-panic (map-get? vaults {vault-id: vault-id})))
      (index (+ (get total-deposited vault-data) (get total-withdrawn vault-data)))
    )
    (map-set vault-history
      {vault-id: vault-id, index: index}
      {
        action: action,
        amount: amount,
        actor: actor,
        height: stacks-block-height
      }
    )
  )
)

;; Public Functions

(define-public (create-vault (beneficiary principal) (unlock-height uint) (name (string-ascii 64)) (description (string-ascii 256)))
  (let
    (
      (vault-id (+ (var-get total-vaults) u1))
    )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (>= unlock-height (+ stacks-block-height MIN-LOCK-PERIOD)) ERR-INVALID-UNLOCK-HEIGHT)
    
    (map-set vaults
      {vault-id: vault-id}
      {
        owner: tx-sender,
        beneficiary: beneficiary,
        balance: u0,
        unlock-height: unlock-height,
        created-at: stacks-block-height,
        active: true,
        total-deposited: u0,
        total-withdrawn: u0
      }
    )
    
    (map-set vault-metadata
      {vault-id: vault-id}
      {name: name, description: description}
    )
    
    (add-vault-to-user tx-sender vault-id)
    (add-vault-to-user beneficiary vault-id)
    (var-set total-vaults vault-id)
    (ok vault-id)
  )
)

(define-public (deposit (vault-id uint) (amount uint))
  (let
    (
      (vault-data (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (get active vault-data) ERR-VAULT-INACTIVE)
    (asserts! (or (is-vault-owner vault-id tx-sender) (is-vault-beneficiary vault-id tx-sender)) ERR-NOT-AUTHORIZED)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set vaults
      {vault-id: vault-id}
      (merge vault-data
        {
          balance: (+ (get balance vault-data) amount),
          total-deposited: (+ (get total-deposited vault-data) amount)
        }
      )
    )
    
    (record-history vault-id "deposit" amount tx-sender)
    (var-set total-deposits (+ (var-get total-deposits) amount))
    (ok true)
  )
)

(define-public (withdraw (vault-id uint) (amount uint))
  (let
    (
      (vault-data (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (get active vault-data) ERR-VAULT-INACTIVE)
    (asserts! (>= (get balance vault-data) amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (is-unlocked vault-id) ERR-TIME-LOCK-ACTIVE)
    (asserts! (is-vault-beneficiary vault-id tx-sender) ERR-NOT-BENEFICIARY)
    
    (try! (as-contract (stx-transfer? amount tx-sender (get beneficiary vault-data))))
    
    (map-set vaults
      {vault-id: vault-id}
      (merge vault-data
        {
          balance: (- (get balance vault-data) amount),
          total-withdrawn: (+ (get total-withdrawn vault-data) amount)
        }
      )
    )
    
    (record-history vault-id "withdraw" amount tx-sender)
    (ok true)
  )
)

(define-public (emergency-withdraw (vault-id uint))
  (let
    (
      (vault-data (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND))
      (balance (get balance vault-data))
    )
    (asserts! (is-vault-owner vault-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> balance u0) ERR-INSUFFICIENT-BALANCE)
    (asserts! (get active vault-data) ERR-VAULT-INACTIVE)
    
    (try! (as-contract (stx-transfer? balance tx-sender (get owner vault-data))))
    
    (map-set vaults
      {vault-id: vault-id}
      (merge vault-data
        {
          balance: u0,
          total-withdrawn: (+ (get total-withdrawn vault-data) balance),
          active: false
        }
      )
    )
    
    (record-history vault-id "emergency-withdraw" balance tx-sender)
    (ok true)
  )
)

(define-public (extend-lock (vault-id uint) (new-unlock-height uint))
  (let
    (
      (vault-data (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (is-vault-owner vault-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> new-unlock-height (get unlock-height vault-data)) ERR-INVALID-UNLOCK-HEIGHT)
    (asserts! (get active vault-data) ERR-VAULT-INACTIVE)
    
    (map-set vaults
      {vault-id: vault-id}
      (merge vault-data {unlock-height: new-unlock-height})
    )
    (ok true)
  )
)

(define-public (close-vault (vault-id uint))
  (let
    (
      (vault-data (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (is-vault-owner vault-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get balance vault-data) u0) ERR-VAULT-LOCKED)
    (asserts! (get active vault-data) ERR-VAULT-INACTIVE)
    
    (map-set vaults
      {vault-id: vault-id}
      (merge vault-data {active: false})
    )
    (ok true)
  )
)

(define-public (approve-withdrawal (vault-id uint))
  (begin
    (asserts! (is-vault-owner vault-id tx-sender) ERR-NOT-AUTHORIZED)
    (map-set vault-approvals {vault-id: vault-id, approver: tx-sender} true)
    (ok true)
  )
)

(define-public (revoke-approval (vault-id uint))
  (begin
    (asserts! (is-vault-owner vault-id tx-sender) ERR-NOT-AUTHORIZED)
    (map-set vault-approvals {vault-id: vault-id, approver: tx-sender} false)
    (ok true)
  )
)

(define-public (toggle-emergency-pause)
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set emergency-pause (not (var-get emergency-pause)))
    (ok (var-get emergency-pause))
  )
)

(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-vault (vault-id uint))
  (ok (map-get? vaults {vault-id: vault-id}))
)

(define-read-only (get-vault-metadata (vault-id uint))
  (ok (map-get? vault-metadata {vault-id: vault-id}))
)

(define-read-only (get-vault-balance (vault-id uint))
  (ok (get balance (unwrap! (map-get? vaults {vault-id: vault-id}) ERR-VAULT-NOT-FOUND)))
)

(define-read-only (get-user-vaults (user principal))
  (ok (map-get? user-vaults {user: user}))
)

(define-read-only (is-vault-unlocked (vault-id uint))
  (ok (is-unlocked vault-id))
)

(define-read-only (get-vault-history (vault-id uint) (index uint))
  (ok (map-get? vault-history {vault-id: vault-id, index: index}))
)

(define-read-only (has-approval (vault-id uint) (approver principal))
  (ok (default-to false (map-get? vault-approvals {vault-id: vault-id, approver: approver})))
)

(define-read-only (get-total-vaults)
  (ok (var-get total-vaults))
)

(define-read-only (get-total-deposits)
  (ok (var-get total-deposits))
)

(define-read-only (get-admin)
  (ok (var-get contract-admin))
)

(define-read-only (is-paused)
  (ok (var-get emergency-pause))
)

