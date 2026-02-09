;; Productivity Loss Aggregator Contract
;; Calculates developer hours lost to inefficient meetings and tracks productivity metrics

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-MEETING-NOT-FOUND (err u201))
(define-constant ERR-INVALID-PARAMETERS (err u202))
(define-constant ERR-ALREADY-RECORDED (err u203))
(define-constant ERR-INVALID-TIME (err u204))
(define-constant ERR-TEAM-NOT-FOUND (err u205))

;; Time constants (in minutes)
(define-constant MINUTES-PER-HOUR u60)
(define-constant MINUTES-PER-DAY u480) ;; 8-hour workday
(define-constant MINUTES-PER-WEEK u2400) ;; 5-day work week

;; Productivity thresholds
(define-constant OVERRUN-THRESHOLD-PERCENT u20) ;; 20% over scheduled time
(define-constant QUICK-SYNC-MAX-MINUTES u15)
(define-constant EXTENDED-MEETING-MINUTES u120)

;; Data Variables
(define-data-var total-meetings-tracked uint u0)
(define-data-var total-minutes-lost uint u0)
(define-data-var total-developer-hours-lost uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map meeting-records
  { meeting-id: (string-ascii 64) }
  {
    scheduled-minutes: uint,
    actual-minutes: uint,
    attendee-count: uint,
    overrun-minutes: uint,
    productivity-loss: uint,
    recorded-by: principal,
    timestamp: uint,
    meeting-type: (string-ascii 32)
  }
)

(define-map team-metrics
  { team-id: (string-ascii 32) }
  {
    total-meetings: uint,
    total-scheduled-minutes: uint,
    total-actual-minutes: uint,
    total-attendee-minutes-lost: uint,
    meetings-overrun: uint,
    quick-syncs-extended: uint
  }
)

(define-map user-metrics
  { user: principal }
  {
    meetings-attended: uint,
    total-time-spent: uint,
    total-time-wasted: uint,
    worst-offender-count: uint
  }
)

(define-map weekly-aggregates
  { week-start-block: uint }
  {
    meetings-count: uint,
    total-loss-minutes: uint,
    affected-developers: uint,
    efficiency-score: uint
  }
)

;; Authorization check
(define-read-only (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Calculate productivity loss in developer-minutes
(define-private (calculate-productivity-loss
  (scheduled-minutes uint)
  (actual-minutes uint)
  (attendee-count uint))
  (let
    (
      (overrun (if (> actual-minutes scheduled-minutes)
                 (- actual-minutes scheduled-minutes)
                 u0))
      (loss-per-person overrun)
      (total-loss (* loss-per-person attendee-count))
    )
    total-loss
  )
)

;; Determine meeting type based on scheduled duration
(define-private (get-meeting-type (scheduled-minutes uint))
  (if (<= scheduled-minutes QUICK-SYNC-MAX-MINUTES)
    "quick-sync"
    (if (<= scheduled-minutes MINUTES-PER-HOUR)
      "standard"
      (if (<= scheduled-minutes EXTENDED-MEETING-MINUTES)
        "extended"
        "marathon"
      )
    )
  )
)

;; Check if meeting significantly overran
(define-private (is-significant-overrun
  (scheduled-minutes uint)
  (actual-minutes uint))
  (let
    (
      (threshold-minutes (/ (* scheduled-minutes (+ u100 OVERRUN-THRESHOLD-PERCENT)) u100))
    )
    (> actual-minutes threshold-minutes)
  )
)

;; Record productivity loss for a meeting
(define-public (record-loss
  (meeting-id (string-ascii 64))
  (scheduled-minutes uint)
  (actual-minutes uint)
  (attendee-count uint)
  (team-id (string-ascii 32)))
  (begin
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (> scheduled-minutes u0) ERR-INVALID-TIME)
    (asserts! (> actual-minutes u0) ERR-INVALID-TIME)
    (asserts! (> attendee-count u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? meeting-records { meeting-id: meeting-id })) ERR-ALREADY-RECORDED)
    
    (let
      (
        (overrun (if (> actual-minutes scheduled-minutes)
                   (- actual-minutes scheduled-minutes)
                   u0))
        (productivity-loss (calculate-productivity-loss scheduled-minutes actual-minutes attendee-count))
        (meeting-type (get-meeting-type scheduled-minutes))
      )
      
      ;; Store meeting record
      (map-set meeting-records
        { meeting-id: meeting-id }
        {
          scheduled-minutes: scheduled-minutes,
          actual-minutes: actual-minutes,
          attendee-count: attendee-count,
          overrun-minutes: overrun,
          productivity-loss: productivity-loss,
          recorded-by: tx-sender,
          timestamp: stacks-block-height,
          meeting-type: meeting-type
        }
      )
      
      ;; Update global statistics
      (var-set total-meetings-tracked (+ (var-get total-meetings-tracked) u1))
      (var-set total-minutes-lost (+ (var-get total-minutes-lost) productivity-loss))
      (var-set total-developer-hours-lost (/ (var-get total-minutes-lost) MINUTES-PER-HOUR))
      
      ;; Update team metrics
      (update-team-metrics team-id scheduled-minutes actual-minutes attendee-count overrun meeting-type)
      
      ;; Update weekly aggregates
      (update-weekly-aggregate productivity-loss attendee-count)
      
      (ok productivity-loss)
    )
  )
)

;; Update team metrics
(define-private (update-team-metrics
  (team-id (string-ascii 32))
  (scheduled-minutes uint)
  (actual-minutes uint)
  (attendee-count uint)
  (overrun uint)
  (meeting-type (string-ascii 32)))
  (match (map-get? team-metrics { team-id: team-id })
    existing-metrics
      (let
        (
          (attendee-minutes-lost (* overrun attendee-count))
          (is-overrun (> overrun u0))
          (is-quick-sync-extended (and (is-eq meeting-type "quick-sync") (> actual-minutes QUICK-SYNC-MAX-MINUTES)))
        )
        (map-set team-metrics
          { team-id: team-id }
          {
            total-meetings: (+ (get total-meetings existing-metrics) u1),
            total-scheduled-minutes: (+ (get total-scheduled-minutes existing-metrics) scheduled-minutes),
            total-actual-minutes: (+ (get total-actual-minutes existing-metrics) actual-minutes),
            total-attendee-minutes-lost: (+ (get total-attendee-minutes-lost existing-metrics) attendee-minutes-lost),
            meetings-overrun: (if is-overrun
                               (+ (get meetings-overrun existing-metrics) u1)
                               (get meetings-overrun existing-metrics)),
            quick-syncs-extended: (if is-quick-sync-extended
                                   (+ (get quick-syncs-extended existing-metrics) u1)
                                   (get quick-syncs-extended existing-metrics))
          }
        )
      )
    ;; First meeting for this team
    (map-set team-metrics
      { team-id: team-id }
      {
        total-meetings: u1,
        total-scheduled-minutes: scheduled-minutes,
        total-actual-minutes: actual-minutes,
        total-attendee-minutes-lost: (* overrun attendee-count),
        meetings-overrun: (if (> overrun u0) u1 u0),
        quick-syncs-extended: (if (and (is-eq meeting-type "quick-sync") (> actual-minutes QUICK-SYNC-MAX-MINUTES)) u1 u0)
      }
    )
  )
)

;; Update weekly aggregate statistics
(define-private (update-weekly-aggregate (productivity-loss uint) (attendee-count uint))
  (let
    (
      (week-block (- stacks-block-height (mod stacks-block-height u1008))) ;; Approximate weekly blocks
    )
    (match (map-get? weekly-aggregates { week-start-block: week-block })
      existing-agg
        (let
          (
            (new-count (+ (get meetings-count existing-agg) u1))
            (new-loss (+ (get total-loss-minutes existing-agg) productivity-loss))
            (new-efficiency (if (> new-count u0)
                             (/ (* u100 new-loss) new-count)
                             u0))
          )
          (map-set weekly-aggregates
            { week-start-block: week-block }
            {
              meetings-count: new-count,
              total-loss-minutes: new-loss,
              affected-developers: (+ (get affected-developers existing-agg) attendee-count),
              efficiency-score: new-efficiency
            }
          )
        )
      ;; First meeting this week
      (map-set weekly-aggregates
        { week-start-block: week-block }
        {
          meetings-count: u1,
          total-loss-minutes: productivity-loss,
          affected-developers: attendee-count,
          efficiency-score: productivity-loss
        }
      )
    )
  )
)

;; Read-only functions
(define-read-only (get-meeting-record (meeting-id (string-ascii 64)))
  (ok (map-get? meeting-records { meeting-id: meeting-id }))
)

(define-read-only (get-team-metrics (team-id (string-ascii 32)))
  (ok (map-get? team-metrics { team-id: team-id }))
)

(define-read-only (get-user-metrics (user principal))
  (ok (map-get? user-metrics { user: user }))
)

(define-read-only (get-weekly-aggregate (week-start-block uint))
  (ok (map-get? weekly-aggregates { week-start-block: week-start-block }))
)

(define-read-only (get-total-loss)
  (ok (var-get total-minutes-lost))
)

(define-read-only (get-total-developer-hours-lost)
  (ok (var-get total-developer-hours-lost))
)

(define-read-only (get-total-meetings-tracked)
  (ok (var-get total-meetings-tracked))
)

(define-read-only (calculate-team-efficiency (team-id (string-ascii 32)))
  (match (map-get? team-metrics { team-id: team-id })
    metrics
      (let
        (
          (scheduled (get total-scheduled-minutes metrics))
          (actual (get total-actual-minutes metrics))
          (efficiency (if (> actual u0)
                       (/ (* scheduled u100) actual)
                       u100))
        )
        (ok efficiency)
      )
    ERR-TEAM-NOT-FOUND
  )
)

(define-read-only (get-daily-loss-estimate)
  (ok (/ (var-get total-minutes-lost) MINUTES-PER-DAY))
)

(define-read-only (get-weekly-loss-estimate)
  (ok (/ (var-get total-minutes-lost) MINUTES-PER-WEEK))
)

;; Admin functions
(define-public (toggle-contract-active)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (var-set contract-active (not (var-get contract-active))))
  )
)

(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; title: productivity-loss-aggregator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

