;; title: reading-list-gravity-well
;; version: 1.0.0
;; summary: Models how links orbit the "Read Later" black hole forever.
;; description:
;;   Tracks reading-list items with priorities and aging so that users can
;;   see which links are realistically going to be read and which are stuck
;;   in long-term orbit.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; constants
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-ITEM-NOT-FOUND (err u200))
(define-constant ERR-ITEM-NOT-OWNER (err u201))
(define-constant ERR-INVALID-PRIORITY (err u202))
(define-constant ERR-BAD-STATUS-TRANSITION (err u203))

;; Simple stand-in for the current block height for this example contract.
(define-constant MOCK-BLOCK-HEIGHT u0)

;; Status values
(define-constant STATUS-QUEUED u0)
(define-constant STATUS-IN-PROGRESS u1)
(define-constant STATUS-ABANDONED u2)
(define-constant STATUS-DONE u3)

(define-constant MIN-PRIORITY u1)
(define-constant MAX-PRIORITY u5)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data vars
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var next-item-id uint u1)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-map items
  { id: uint }
  {
    owner: principal,
    url: (string-ascii 512),
    title: (string-ascii 80),
    added-height: uint,
    priority: uint,
    status: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; private helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (fetch-item (item-id uint))
  (map-get? items { id: item-id }))

(define-private (ensure-item-owner (item-id uint))
  (match (fetch-item item-id)
    item (if (is-eq (get owner item) tx-sender)
              (ok item)
              ERR-ITEM-NOT-OWNER)
    ERR-ITEM-NOT-FOUND))

(define-private (valid-priority? (p uint))
  (and (<= MIN-PRIORITY p) (<= p MAX-PRIORITY)))

(define-private (compute-age (added uint))
  (if (>= MOCK-BLOCK-HEIGHT added)
      (- MOCK-BLOCK-HEIGHT added)
      u0))

(define-private (update-item
  (item-id uint)
  (new-status uint)
  (maybe-priority (optional uint)))
  (let
    (
      (item (unwrap! (ensure-item-owner item-id) ERR-ITEM-NOT-OWNER))
      (current-status (get status item))
      (current-priority (get priority item))
    )
    (if (is-eq current-status STATUS-DONE)
        ERR-BAD-STATUS-TRANSITION
        (let
          (
            (next-priority
              (match maybe-priority
                p p
                current-priority))
          )
          (if (not (valid-priority? next-priority))
              ERR-INVALID-PRIORITY
              (begin
                (map-set items
                  { id: item-id }
                  {
                    owner: (get owner item),
                    url: (get url item),
                    title: (get title item),
                    added-height: (get added-height item),
                    priority: next-priority,
                    status: new-status
                  })
                (ok true)))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public user functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (add-item
  (url (string-ascii 512))
  (title (string-ascii 80))
  (priority uint))
  (begin
    (if (not (valid-priority? priority))
        ERR-INVALID-PRIORITY
        (let
          ((item-id (var-get next-item-id)))
          (var-set next-item-id (+ item-id u1))
          (map-set items
            { id: item-id }
            {
              owner: tx-sender,
              url: url,
              title: title,
              added-height: MOCK-BLOCK-HEIGHT,
              priority: priority,
              status: STATUS-QUEUED
            })
          (ok item-id))))
)

(define-public (start-reading (item-id uint))
  (update-item item-id STATUS-IN-PROGRESS none))

(define-public (finish-reading (item-id uint))
  (update-item item-id STATUS-DONE none))

(define-public (abandon-item (item-id uint))
  (update-item item-id STATUS-ABANDONED none))

(define-public (promote-priority (item-id uint))
  (let
    (
      (item (unwrap! (ensure-item-owner item-id) ERR-ITEM-NOT-OWNER))
      (current (get priority item))
      (target (if (< current MAX-PRIORITY) (+ current u1) current))
    )
    (update-item item-id (get status item) (some target))))

(define-public (lower-priority (item-id uint))
  (let
    (
      (item (unwrap! (ensure-item-owner item-id) ERR-ITEM-NOT-OWNER))
      (current (get priority item))
      (target (if (> current MIN-PRIORITY) (- current u1) current))
    )
    (update-item item-id (get status item) (some target))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; read-only functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-item (item-id uint))
  (map-get? items { id: item-id }))

(define-read-only (get-item-age (item-id uint))
  (match (fetch-item item-id)
    item (ok (compute-age (get added-height item)))
    ERR-ITEM-NOT-FOUND))

(define-read-only (is-done (item-id uint))
  (match (fetch-item item-id)
    item (ok (is-eq (get status item) STATUS-DONE))
    ERR-ITEM-NOT-FOUND))

(define-read-only (is-orbiting (item-id uint) (age-threshold uint))
  (match (fetch-item item-id)
    item
      (let
        (
          (age (compute-age (get added-height item)))
          (status (get status item))
        )
        (ok (and (>= age age-threshold)
                 (or (is-eq status STATUS-QUEUED)
                     (is-eq status STATUS-IN-PROGRESS)))))
    ERR-ITEM-NOT-FOUND))

(define-read-only (owner-of (item-id uint))
  (match (fetch-item item-id)
    item (ok (get owner item))
    ERR-ITEM-NOT-FOUND))
