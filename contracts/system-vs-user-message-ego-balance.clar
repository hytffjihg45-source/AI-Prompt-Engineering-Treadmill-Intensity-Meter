;; title: system-vs-user-message-ego-balance
;; version: 1.0.0
;; summary: Models prompt dominance fights with diminishing returns
;; description: Tracks the internal struggle between system prompts and user messages,
;;              measuring ego balance scores and iteration efficiency

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-weight (err u101))
(define-constant err-session-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-balance (err u104))
(define-constant max-weight u100)
(define-constant optimal-balance-threshold u10)
(define-constant diminishing-return-factor u85)

;; Data Variables
(define-data-var total-sessions uint u0)
(define-data-var global-balance-score uint u50)
(define-data-var leaderboard-size uint u0)

;; Data Maps
(define-map prompt-sessions
  principal
  {
    system-weight: uint,
    user-weight: uint,
    iteration-count: uint,
    balance-score: uint,
    diminishing-coefficient: uint,
    total-score: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map session-history
  { user: principal, session-id: uint }
  {
    system-weight: uint,
    user-weight: uint,
    balance-score: uint,
    timestamp: uint
  }
)

(define-map balance-achievements
  principal
  {
    optimal-balance-found: bool,
    total-iterations: uint,
    best-score: uint,
    worst-score: uint,
    achievement-level: uint
  }
)

(define-map leaderboard
  uint
  { user: principal, score: uint }
)

;; Private Functions

(define-private (calculate-balance-score (system-weight uint) (user-weight uint))
  (let
    (
      (total-weight (+ system-weight user-weight))
      (system-ratio (/ (* system-weight u100) total-weight))
      (user-ratio (/ (* user-weight u100) total-weight))
      (difference (if (> system-ratio user-ratio)
                    (- system-ratio user-ratio)
                    (- user-ratio system-ratio)))
      (balance-score (- u100 difference))
    )
    balance-score
  )
)

(define-private (calculate-diminishing-coefficient (iteration-count uint))
  (let
    (
      (base-coefficient u100)
      (decay-rate (/ iteration-count u10))
      (coefficient (if (> decay-rate u50)
                     u50
                     (- base-coefficient decay-rate)))
    )
    coefficient
  )
)

(define-private (is-optimal-balance (balance-score uint))
  (and (>= balance-score (- u50 optimal-balance-threshold))
       (<= balance-score (+ u50 optimal-balance-threshold)))
)

(define-private (update-leaderboard (user principal) (score uint))
  (let
    (
      (current-size (var-get leaderboard-size))
    )
    (if (< current-size u10)
      (begin
        (map-set leaderboard current-size { user: user, score: score })
        (var-set leaderboard-size (+ current-size u1))
        true
      )
      true
    )
  )
)

;; Public Functions

(define-public (start-session (system-weight uint) (user-weight uint))
  (let
    (
      (sender tx-sender)
      (existing-session (map-get? prompt-sessions sender))
      (balance-score (calculate-balance-score system-weight user-weight))
      (session-count (var-get total-sessions))
    )
    (asserts! (and (<= system-weight max-weight) (<= user-weight max-weight)) err-invalid-weight)
    (asserts! (is-none existing-session) err-already-exists)
    
    (map-set prompt-sessions sender {
      system-weight: system-weight,
      user-weight: user-weight,
      iteration-count: u1,
      balance-score: balance-score,
      diminishing-coefficient: u100,
      total-score: balance-score,
      is-active: true,
      created-at: stacks-block-height
    })
    
    (map-set session-history { user: sender, session-id: session-count } {
      system-weight: system-weight,
      user-weight: user-weight,
      balance-score: balance-score,
      timestamp: stacks-block-height
    })
    
    (var-set total-sessions (+ session-count u1))
    (ok balance-score)
  )
)

(define-public (update-session (system-weight uint) (user-weight uint))
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? prompt-sessions sender) err-session-not-found))
      (new-iteration (+ (get iteration-count session) u1))
      (new-balance-score (calculate-balance-score system-weight user-weight))
      (new-coefficient (calculate-diminishing-coefficient new-iteration))
      (adjusted-score (/ (* new-balance-score new-coefficient) u100))
      (new-total-score (+ (get total-score session) adjusted-score))
    )
    (asserts! (and (<= system-weight max-weight) (<= user-weight max-weight)) err-invalid-weight)
    (asserts! (get is-active session) err-invalid-balance)
    
    (map-set prompt-sessions sender (merge session {
      system-weight: system-weight,
      user-weight: user-weight,
      iteration-count: new-iteration,
      balance-score: new-balance-score,
      diminishing-coefficient: new-coefficient,
      total-score: new-total-score
    }))
    
    (ok new-balance-score)
  )
)

(define-public (finalize-session)
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? prompt-sessions sender) err-session-not-found))
      (balance-score (get balance-score session))
      (total-score (get total-score session))
      (iterations (get iteration-count session))
      (achievement (default-to 
        { optimal-balance-found: false, total-iterations: u0, best-score: u0, worst-score: u100, achievement-level: u0 }
        (map-get? balance-achievements sender)))
      (is-optimal (is-optimal-balance balance-score))
      (new-best (if (> balance-score (get best-score achievement)) balance-score (get best-score achievement)))
      (new-worst (if (< balance-score (get worst-score achievement)) balance-score (get worst-score achievement)))
      (new-level (if is-optimal (+ (get achievement-level achievement) u1) (get achievement-level achievement)))
    )
    (asserts! (get is-active session) err-invalid-balance)
    
    (map-set prompt-sessions sender (merge session { is-active: false }))
    
    (map-set balance-achievements sender {
      optimal-balance-found: (or is-optimal (get optimal-balance-found achievement)),
      total-iterations: (+ (get total-iterations achievement) iterations),
      best-score: new-best,
      worst-score: new-worst,
      achievement-level: new-level
    })
    
    (update-leaderboard sender total-score)
    (ok total-score)
  )
)

(define-public (reset-session)
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? prompt-sessions sender) err-session-not-found))
    )
    (map-delete prompt-sessions sender)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-session (user principal))
  (ok (map-get? prompt-sessions user))
)

(define-read-only (get-balance-score (user principal))
  (ok (get balance-score (unwrap! (map-get? prompt-sessions user) err-session-not-found)))
)

(define-read-only (get-achievements (user principal))
  (ok (map-get? balance-achievements user))
)

(define-read-only (get-session-history (user principal) (session-id uint))
  (ok (map-get? session-history { user: user, session-id: session-id }))
)

(define-read-only (get-total-sessions)
  (ok (var-get total-sessions))
)

(define-read-only (get-global-balance)
  (ok (var-get global-balance-score))
)

(define-read-only (get-leaderboard-entry (position uint))
  (ok (map-get? leaderboard position))
)

(define-read-only (is-session-active (user principal))
  (ok (get is-active (unwrap! (map-get? prompt-sessions user) err-session-not-found)))
)

