;; No-Agenda Red Flag Scorer Contract
;; This contract evaluates meeting invites and assigns risk levels based on indicators of unproductive meetings

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-MEETING-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PARAMETERS (err u102))
(define-constant ERR-MEETING-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-ATTENDEE-COUNT (err u104))
(define-constant ERR-INVALID-DURATION (err u105))

;; Risk level thresholds
(define-constant RISK-LOW u25)
(define-constant RISK-MEDIUM u50)
(define-constant RISK-HIGH u75)
(define-constant RISK-CRITICAL u90)

;; Scoring weights
(define-constant WEIGHT-NO-AGENDA u30)
(define-constant WEIGHT-NO-END-TIME u25)
(define-constant WEIGHT-EXCESSIVE-ATTENDEES u20)
(define-constant WEIGHT-INSUFFICIENT-PREP u15)
(define-constant WEIGHT-POOR-HISTORY u10)

;; Attendee thresholds
(define-constant MAX-PRODUCTIVE-ATTENDEES u8)
(define-constant CRITICAL-ATTENDEE-COUNT u15)

;; Data Variables
(define-data-var total-meetings-scored uint u0)
(define-data-var total-red-flags uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map meetings
  { meeting-id: (string-ascii 64) }
  {
    organizer: principal,
    has-agenda: bool,
    attendee-count: uint,
    has-end-time: bool,
    prep-time-hours: uint,
    duration-minutes: uint,
    risk-score: uint,
    timestamp: uint,
    is-recurring: bool
  }
)

(define-map meeting-history
  { organizer: principal }
  {
    total-meetings: uint,
    high-risk-meetings: uint,
    average-risk-score: uint
  }
)

(define-map meeting-outcomes
  { meeting-id: (string-ascii 64) }
  {
    was-productive: bool,
    actual-duration: uint,
    feedback-score: uint,
    recorded-by: principal
  }
)

;; Authorization checks
(define-read-only (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Calculate risk score based on meeting parameters
(define-private (calculate-risk-score 
  (has-agenda bool)
  (attendee-count uint)
  (has-end-time bool)
  (prep-time-hours uint)
  (organizer-history uint))
  (let
    (
      (agenda-penalty (if has-agenda u0 WEIGHT-NO-AGENDA))
      (end-time-penalty (if has-end-time u0 WEIGHT-NO-END-TIME))
      (attendee-penalty (calculate-attendee-penalty attendee-count))
      (prep-penalty (calculate-prep-penalty prep-time-hours))
      (history-penalty (calculate-history-penalty organizer-history))
    )
    (+ agenda-penalty end-time-penalty attendee-penalty prep-penalty history-penalty)
  )
)

;; Calculate penalty based on attendee count
(define-private (calculate-attendee-penalty (attendee-count uint))
  (if (<= attendee-count MAX-PRODUCTIVE-ATTENDEES)
    u0
    (if (>= attendee-count CRITICAL-ATTENDEE-COUNT)
      WEIGHT-EXCESSIVE-ATTENDEES
      (/ (* WEIGHT-EXCESSIVE-ATTENDEES (- attendee-count MAX-PRODUCTIVE-ATTENDEES)) 
         (- CRITICAL-ATTENDEE-COUNT MAX-PRODUCTIVE-ATTENDEES))
    )
  )
)

;; Calculate penalty based on preparation time
(define-private (calculate-prep-penalty (prep-time-hours uint))
  (if (>= prep-time-hours u24)
    u0
    (if (<= prep-time-hours u2)
      WEIGHT-INSUFFICIENT-PREP
      (/ (* WEIGHT-INSUFFICIENT-PREP (- u24 prep-time-hours)) u22)
    )
  )
)

;; Calculate penalty based on organizer's historical risk score
(define-private (calculate-history-penalty (avg-risk uint))
  (if (>= avg-risk RISK-HIGH)
    WEIGHT-POOR-HISTORY
    (/ (* WEIGHT-POOR-HISTORY avg-risk) u100)
  )
)

;; Get organizer's average risk score
(define-read-only (get-organizer-average-risk (organizer principal))
  (match (map-get? meeting-history { organizer: organizer })
    history (ok (get average-risk-score history))
    (ok u0)
  )
)

;; Score a meeting invite
(define-public (score-meeting
  (meeting-id (string-ascii 64))
  (has-agenda bool)
  (attendee-count uint)
  (has-end-time bool)
  (prep-time-hours uint)
  (duration-minutes uint)
  (is-recurring bool))
  (begin
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> attendee-count u0) ERR-INVALID-ATTENDEE-COUNT)
    (asserts! (> duration-minutes u0) ERR-INVALID-DURATION)
    (asserts! (is-none (map-get? meetings { meeting-id: meeting-id })) ERR-MEETING-ALREADY-EXISTS)
    
    (let
      (
        (organizer tx-sender)
        (organizer-avg-risk (unwrap! (get-organizer-average-risk organizer) ERR-NOT-AUTHORIZED))
        (risk-score (calculate-risk-score has-agenda attendee-count has-end-time prep-time-hours organizer-avg-risk))
      )
      
      ;; Store meeting data
      (map-set meetings
        { meeting-id: meeting-id }
        {
          organizer: organizer,
          has-agenda: has-agenda,
          attendee-count: attendee-count,
          has-end-time: has-end-time,
          prep-time-hours: prep-time-hours,
          duration-minutes: duration-minutes,
          risk-score: risk-score,
          timestamp: stacks-block-height,
          is-recurring: is-recurring
        }
      )
      
      ;; Update statistics
      (var-set total-meetings-scored (+ (var-get total-meetings-scored) u1))
      (if (>= risk-score RISK-HIGH)
        (var-set total-red-flags (+ (var-get total-red-flags) u1))
        true
      )
      
      ;; Update organizer history
      (update-organizer-history organizer risk-score)
      
      (ok risk-score)
    )
  )
)

;; Update organizer's meeting history
(define-private (update-organizer-history (organizer principal) (new-risk-score uint))
  (match (map-get? meeting-history { organizer: organizer })
    existing-history
      (let
        (
          (total (+ (get total-meetings existing-history) u1))
          (high-risk (if (>= new-risk-score RISK-HIGH)
                       (+ (get high-risk-meetings existing-history) u1)
                       (get high-risk-meetings existing-history)))
          (current-avg (get average-risk-score existing-history))
          (new-avg (/ (+ (* current-avg (get total-meetings existing-history)) new-risk-score) total))
        )
        (map-set meeting-history
          { organizer: organizer }
          {
            total-meetings: total,
            high-risk-meetings: high-risk,
            average-risk-score: new-avg
          }
        )
      )
    ;; First meeting for this organizer
    (map-set meeting-history
      { organizer: organizer }
      {
        total-meetings: u1,
        high-risk-meetings: (if (>= new-risk-score RISK-HIGH) u1 u0),
        average-risk-score: new-risk-score
      }
    )
  )
)

;; Record meeting outcome
(define-public (record-outcome
  (meeting-id (string-ascii 64))
  (was-productive bool)
  (actual-duration uint)
  (feedback-score uint))
  (begin
    (asserts! (is-some (map-get? meetings { meeting-id: meeting-id })) ERR-MEETING-NOT-FOUND)
    (asserts! (<= feedback-score u100) ERR-INVALID-PARAMETERS)
    
    (ok (map-set meeting-outcomes
      { meeting-id: meeting-id }
      {
        was-productive: was-productive,
        actual-duration: actual-duration,
        feedback-score: feedback-score,
        recorded-by: tx-sender
      }
    ))
  )
)

;; Read-only functions
(define-read-only (get-meeting-score (meeting-id (string-ascii 64)))
  (match (map-get? meetings { meeting-id: meeting-id })
    meeting (ok (get risk-score meeting))
    ERR-MEETING-NOT-FOUND
  )
)

(define-read-only (get-meeting-details (meeting-id (string-ascii 64)))
  (ok (map-get? meetings { meeting-id: meeting-id }))
)

(define-read-only (get-organizer-stats (organizer principal))
  (ok (map-get? meeting-history { organizer: organizer }))
)

(define-read-only (get-meeting-outcome (meeting-id (string-ascii 64)))
  (ok (map-get? meeting-outcomes { meeting-id: meeting-id }))
)

(define-read-only (get-total-meetings-scored)
  (ok (var-get total-meetings-scored))
)

(define-read-only (get-total-red-flags)
  (ok (var-get total-red-flags))
)

(define-read-only (get-risk-level (risk-score uint))
  (ok
    (if (< risk-score RISK-LOW)
      "LOW"
      (if (< risk-score RISK-MEDIUM)
        "MEDIUM"
        (if (< risk-score RISK-HIGH)
          "HIGH"
          "CRITICAL"
        )
      )
    )
  )
)

;; Admin functions
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (var-set contract-paused (not (var-get contract-paused))))
  )
)

(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

;; title: no-agenda-red-flag-scorer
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

