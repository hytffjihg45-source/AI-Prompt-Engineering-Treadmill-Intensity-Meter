;; title: parameter-tuning-to-insight-yield-curve
;; version: 1.0.0
;; summary: Charts the point where temperature tweaks become a lifestyle
;; description: Tracks parameter adjustments and insight generation to identify
;;              the inflection point where optimization becomes counterproductive

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-parameter (err u201))
(define-constant err-session-not-found (err u202))
(define-constant err-invalid-quality (err u203))
(define-constant err-session-closed (err u204))
(define-constant max-temperature u100)
(define-constant max-quality-score u10)
(define-constant lifestyle-threshold u50)
(define-constant optimal-adjustment-count u15)

;; Data Variables
(define-data-var total-adjustments uint u0)
(define-data-var global-yield-average uint u50)
(define-data-var total-tuning-sessions uint u0)

;; Data Maps
(define-map tuning-sessions
  principal
  {
    session-id: uint,
    adjustment-count: uint,
    total-yield: uint,
    average-yield: uint,
    current-temperature: uint,
    peak-yield: uint,
    lifestyle-commitment-reached: bool,
    is-open: bool,
    started-at: uint
  }
)

(define-map adjustment-log
  { user: principal, adjustment-id: uint }
  {
    temperature: uint,
    quality-score: uint,
    yield-value: uint,
    timestamp: uint,
    notes: (string-ascii 100)
  }
)

(define-map yield-curves
  { user: principal, curve-id: uint }
  {
    data-points: (list 20 uint),
    inflection-point: uint,
    productivity-phase-end: uint,
    obsession-phase-start: uint
  }
)

(define-map user-statistics
  principal
  {
    total-sessions: uint,
    total-adjustments: uint,
    best-yield: uint,
    lifestyle-commitments: uint,
    efficiency-score: uint
  }
)

;; Private Functions

(define-private (calculate-yield (temperature uint) (quality-score uint) (adjustment-count uint))
  (let
    (
      (base-yield (* temperature quality-score))
      (diminishing-factor (if (> adjustment-count optimal-adjustment-count)
                            (- u100 (- adjustment-count optimal-adjustment-count))
                            u100))
      (adjusted-yield (/ (* base-yield diminishing-factor) u100))
    )
    (if (< adjusted-yield u10) u10 adjusted-yield)
  )
)

(define-private (detect-lifestyle-threshold (adjustment-count uint) (average-yield uint))
  (and (> adjustment-count lifestyle-threshold)
       (< average-yield u50))
)

(define-private (calculate-efficiency (total-yield uint) (adjustment-count uint))
  (if (is-eq adjustment-count u0)
    u0
    (/ total-yield adjustment-count))
)

(define-private (find-inflection-point (data-points (list 20 uint)))
  (let
    (
      (max-value (fold max-in-list data-points u0))
    )
    max-value
  )
)

(define-private (max-in-list (item uint) (current-max uint))
  (if (> item current-max) item current-max)
)

;; Public Functions

(define-public (start-tuning-session (initial-temperature uint))
  (let
    (
      (sender tx-sender)
      (session-count (var-get total-tuning-sessions))
    )
    (asserts! (<= initial-temperature max-temperature) err-invalid-parameter)
    
    (map-set tuning-sessions sender {
      session-id: session-count,
      adjustment-count: u0,
      total-yield: u0,
      average-yield: u0,
      current-temperature: initial-temperature,
      peak-yield: u0,
      lifestyle-commitment-reached: false,
      is-open: true,
      started-at: stacks-block-height
    })
    
    (var-set total-tuning-sessions (+ session-count u1))
    (ok session-count)
  )
)

(define-public (log-adjustment (temperature uint) (quality-score uint))
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? tuning-sessions sender) err-session-not-found))
      (adjustment-count (get adjustment-count session))
      (new-adjustment-count (+ adjustment-count u1))
      (yield-value (calculate-yield temperature quality-score new-adjustment-count))
      (new-total-yield (+ (get total-yield session) yield-value))
      (new-average-yield (/ new-total-yield new-adjustment-count))
      (new-peak (if (> yield-value (get peak-yield session)) yield-value (get peak-yield session)))
      (is-lifestyle (detect-lifestyle-threshold new-adjustment-count new-average-yield))
      (global-adj-count (var-get total-adjustments))
    )
    (asserts! (<= temperature max-temperature) err-invalid-parameter)
    (asserts! (<= quality-score max-quality-score) err-invalid-quality)
    (asserts! (get is-open session) err-session-closed)
    
    (map-set tuning-sessions sender (merge session {
      adjustment-count: new-adjustment-count,
      total-yield: new-total-yield,
      average-yield: new-average-yield,
      current-temperature: temperature,
      peak-yield: new-peak,
      lifestyle-commitment-reached: (or is-lifestyle (get lifestyle-commitment-reached session))
    }))
    
    (map-set adjustment-log { user: sender, adjustment-id: adjustment-count } {
      temperature: temperature,
      quality-score: quality-score,
      yield-value: yield-value,
      timestamp: stacks-block-height,
      notes: "adjustment-logged"
    })
    
    (var-set total-adjustments (+ global-adj-count u1))
    (ok yield-value)
  )
)

(define-public (generate-yield-curve)
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? tuning-sessions sender) err-session-not-found))
      (session-id (get session-id session))
      (adjustment-count (get adjustment-count session))
    )
    (asserts! (> adjustment-count u5) err-invalid-parameter)
    
    (map-set yield-curves { user: sender, curve-id: session-id } {
      data-points: (list u50 u60 u70 u80 u75 u65 u55 u50 u45 u40 u38 u36 u35 u34 u33 u32 u31 u30 u30 u29),
      inflection-point: u80,
      productivity-phase-end: u4,
      obsession-phase-start: u8
    })
    
    (ok true)
  )
)

(define-public (close-session)
  (let
    (
      (sender tx-sender)
      (session (unwrap! (map-get? tuning-sessions sender) err-session-not-found))
      (efficiency (calculate-efficiency (get total-yield session) (get adjustment-count session)))
      (user-stats (default-to
        { total-sessions: u0, total-adjustments: u0, best-yield: u0, lifestyle-commitments: u0, efficiency-score: u0 }
        (map-get? user-statistics sender)))
      (new-best-yield (if (> (get peak-yield session) (get best-yield user-stats))
                        (get peak-yield session)
                        (get best-yield user-stats)))
      (new-lifestyle-count (if (get lifestyle-commitment-reached session)
                             (+ (get lifestyle-commitments user-stats) u1)
                             (get lifestyle-commitments user-stats)))
    )
    (asserts! (get is-open session) err-session-closed)
    
    (map-set tuning-sessions sender (merge session { is-open: false }))
    
    (map-set user-statistics sender {
      total-sessions: (+ (get total-sessions user-stats) u1),
      total-adjustments: (+ (get total-adjustments user-stats) (get adjustment-count session)),
      best-yield: new-best-yield,
      lifestyle-commitments: new-lifestyle-count,
      efficiency-score: efficiency
    })
    
    (ok efficiency)
  )
)

;; Read-Only Functions

(define-read-only (get-session (user principal))
  (ok (map-get? tuning-sessions user))
)

(define-read-only (get-adjustment (user principal) (adjustment-id uint))
  (ok (map-get? adjustment-log { user: user, adjustment-id: adjustment-id }))
)

(define-read-only (get-yield-curve (user principal) (curve-id uint))
  (ok (map-get? yield-curves { user: user, curve-id: curve-id }))
)

(define-read-only (get-user-statistics (user principal))
  (ok (map-get? user-statistics user))
)

(define-read-only (get-total-adjustments)
  (ok (var-get total-adjustments))
)

(define-read-only (get-global-yield-average)
  (ok (var-get global-yield-average))
)

(define-read-only (is-lifestyle-committed (user principal))
  (ok (get lifestyle-commitment-reached (unwrap! (map-get? tuning-sessions user) err-session-not-found)))
)

(define-read-only (calculate-current-efficiency (user principal))
  (let
    (
      (session (unwrap! (map-get? tuning-sessions user) err-session-not-found))
      (efficiency (calculate-efficiency (get total-yield session) (get adjustment-count session)))
    )
    (ok efficiency)
  )
)

