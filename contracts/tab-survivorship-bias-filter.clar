;; title: tab-survivorship-bias-filter
;; version: 1.0.0
;; summary: Auto-closes tabs whose usefulness expired last Wednesday.
;; description:
;;   Models browser tabs as on-chain records with an importance score and
;;   last-activity timestamp. Tabs that have been idle for too long and that
;;   are not very important become candidates for automatic closure.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; constants
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-TAB-NOT-FOUND (err u100))
(define-constant ERR-NOT-OWNER (err u101))
(define-constant ERR-INVALID-IMPORTANCE (err u102))
(define-constant ERR-NOT-OPEN (err u103))
(define-constant ERR-NOT-CLOSABLE (err u104))
(define-constant ERR-NOT-AUTHORIZED (err u105))

;; Simple stand-in for the current block height for this example contract.
(define-constant MOCK-BLOCK-HEIGHT u0)

;; Tab status values
(define-constant STATUS-OPEN u0)
(define-constant STATUS-SNOOZED u1)
(define-constant STATUS-CLOSED u2)

;; Reasonable defaults, tweakable via `set-config`.
(define-constant DEFAULT-EXPIRY-HORIZON u144)          ;; ~1 day of blocks
(define-constant DEFAULT-MIN-IMPORTANCE u60)           ;; 0-100 scale

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data vars
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Monotonically increasing tab identifier.
(define-data-var next-tab-id uint u1)

;; How many blocks of inactivity before a tab becomes stale.
(define-data-var expiry-horizon uint DEFAULT-EXPIRY-HORIZON)

;; Tabs with importance >= this value never auto-close.
(define-data-var min-importance-for-survival uint DEFAULT-MIN-IMPORTANCE)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Primary registry of tabs.
(define-map tabs
  { id: uint }
  {
    owner: principal,
    url: (string-ascii 512),
    label: (string-ascii 64),
    last-touch: uint,
    importance: uint,
    status: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; private helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (fetch-tab (tab-id uint))
  (map-get? tabs { id: tab-id }))

(define-private (ensure-tab-owner (tab-id uint))
  (match (fetch-tab tab-id)
    tab (if (is-eq (get owner tab) tx-sender)
             (ok tab)
             ERR-NOT-OWNER)
    ERR-TAB-NOT-FOUND))

(define-private (compute-idle-age (last-touch uint))
  (if (>= MOCK-BLOCK-HEIGHT last-touch)
      (- MOCK-BLOCK-HEIGHT last-touch)
      u0))

(define-private (tab-can-auto-close (tab-id uint))
  (match (fetch-tab tab-id)
    tab
      (let
        (
          (age (compute-idle-age (get last-touch tab)))
          (horizon (var-get expiry-horizon))
          (min-imp (var-get min-importance-for-survival))
          (importance (get importance tab))
          (status (get status tab))
        )
        (if (or (is-eq status STATUS-CLOSED)
                (is-eq status STATUS-SNOOZED))
            (ok false)
            (ok (and (> age horizon)
                     (< importance min-imp)))))
    ERR-TAB-NOT-FOUND))

(define-private (update-tab-status (tab-id uint) (new-status uint))
  (match (fetch-tab tab-id)
    tab
      (begin
        (map-set tabs
          { id: tab-id }
          {
            owner: (get owner tab),
            url: (get url tab),
            label: (get label tab),
            last-touch: (get last-touch tab),
            importance: (get importance tab),
            status: new-status
          })
        (ok true))
    ERR-TAB-NOT-FOUND))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public admin functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-config (new-expiry-horizon uint) (new-min-importance uint))
  (if (> new-min-importance u100)
      ERR-INVALID-IMPORTANCE
      (begin
        (var-set expiry-horizon new-expiry-horizon)
        (var-set min-importance-for-survival new-min-importance)
        (ok true))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public user functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (create-tab
    (url (string-ascii 512))
    (label (string-ascii 64))
    (importance uint))
  (begin
    (if (> importance u100)
        ERR-INVALID-IMPORTANCE
        (let
          ((tab-id (var-get next-tab-id)))
          (var-set next-tab-id (+ tab-id u1))
          (map-set tabs
            { id: tab-id }
            {
              owner: tx-sender,
              url: url,
              label: label,
              last-touch: MOCK-BLOCK-HEIGHT,
              importance: importance,
              status: STATUS-OPEN
            })
          (ok tab-id))))
)

(define-public (touch-tab (tab-id uint) (maybe-importance (optional uint)))
  (let
    (
      (tab (unwrap! (ensure-tab-owner tab-id) ERR-NOT-OWNER))
      (new-importance
        (match maybe-importance
          importance importance
          (get importance tab)))
    )
    (if (> new-importance u100)
        ERR-INVALID-IMPORTANCE
        (begin
          (map-set tabs
            { id: tab-id }
            {
              owner: (get owner tab),
              url: (get url tab),
              label: (get label tab),
              last-touch: MOCK-BLOCK-HEIGHT,
              importance: new-importance,
              status: STATUS-OPEN
            })
          (ok true)))))

(define-public (set-status-snoozed (tab-id uint))
  (let ((tab (unwrap! (ensure-tab-owner tab-id) ERR-NOT-OWNER)))
    (update-tab-status tab-id STATUS-SNOOZED)))

(define-public (set-status-open (tab-id uint))
  (let ((tab (unwrap! (ensure-tab-owner tab-id) ERR-NOT-OWNER)))
    (update-tab-status tab-id STATUS-OPEN)))

(define-public (set-status-closed (tab-id uint))
  (let ((tab (unwrap! (ensure-tab-owner tab-id) ERR-NOT-OWNER)))
    (update-tab-status tab-id STATUS-CLOSED)))

;; Evaluate whether a tab should auto-close under the survivorship rules.
;; Anyone may call this; it only closes tabs that qualify.
(define-public (evaluate-tab (tab-id uint))
  (match (fetch-tab tab-id)
    tab
      (let
        (
          (status (get status tab))
        )
        (if (or (is-eq status STATUS-CLOSED)
                (is-eq status STATUS-SNOOZED))
            ERR-NOT-CLOSABLE
            (match (tab-can-auto-close tab-id)
              can-close
                (if can-close
                    (begin
                      (unwrap! (update-tab-status tab-id STATUS-CLOSED) ERR-NOT-CLOSABLE)
                      (ok true))
                    ERR-NOT-CLOSABLE)
              err-code (err err-code))))
    ERR-TAB-NOT-FOUND))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; read-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-tab (tab-id uint))
  (map-get? tabs { id: tab-id }))

(define-read-only (get-config)
  {
    expiry-horizon: (var-get expiry-horizon),
    min-importance-for-survival: (var-get min-importance-for-survival)
  })

(define-read-only (get-tab-idle-age (tab-id uint))
  (match (fetch-tab tab-id)
    tab (ok (compute-idle-age (get last-touch tab)))
    ERR-TAB-NOT-FOUND))

(define-read-only (is-tab-stale (tab-id uint))
  (match (tab-can-auto-close tab-id)
    can-close (ok can-close)
    err-code (err err-code)))

(define-read-only (is-tab-open (tab-id uint))
  (match (fetch-tab tab-id)
    tab (ok (is-eq (get status tab) STATUS-OPEN))
    ERR-TAB-NOT-FOUND))

(define-read-only (owner-of (tab-id uint))
  (match (fetch-tab tab-id)
    tab (ok (get owner tab))
    ERR-TAB-NOT-FOUND))
