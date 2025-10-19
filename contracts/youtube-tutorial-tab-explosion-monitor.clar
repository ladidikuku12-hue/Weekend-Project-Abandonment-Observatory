;; YouTube Tutorial Tab Explosion Monitor
;; Tracks the exponential growth of 'How to build X' browser tabs versus actual project completion
;; Monitors procrastination patterns and tutorial consumption behavior

;; ==============================================
;; CONSTANTS
;; ==============================================

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-insufficient-tabs (err u104))
(define-constant err-project-completed (err u105))

;; Tab explosion severity levels
(define-constant tab-threshold-mild u10)
(define-constant tab-threshold-severe u25)
(define-constant tab-threshold-critical u50)
(define-constant tab-threshold-terminal u100)

;; Project completion status codes
(define-constant status-planned u0)
(define-constant status-started u1)
(define-constant status-stalled u2)
(define-constant status-abandoned u3)
(define-constant status-completed u4)

;; ==============================================
;; DATA STRUCTURES
;; ==============================================

;; Main project tracking map
(define-map projects
    { project-id: uint }
    {
        creator: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        initial-tabs: uint,
        current-tabs: uint,
        max-tabs-reached: uint,
        status: uint,
        created-at: uint,
        last-updated: uint,
        completion-percentage: uint,
        tutorial-sources: (list 20 (string-ascii 100)),
        procrastination-score: uint
    }
)

;; Tab explosion events tracking
(define-map tab-explosions
    { project-id: uint, explosion-id: uint }
    {
        timestamp: uint,
        tabs-before: uint,
        tabs-after: uint,
        trigger-tutorial: (string-ascii 100),
        explosion-severity: uint,
        notes: (string-ascii 200)
    }
)

;; User statistics tracking
(define-map user-stats
    { user: principal }
    {
        total-projects: uint,
        completed-projects: uint,
        abandoned-projects: uint,
        total-tabs-opened: uint,
        highest-tab-count: uint,
        avg-completion-rate: uint,
        procrastination-level: uint,
        tutorial-addiction-score: uint
    }
)

;; Tutorial source popularity tracking
(define-map tutorial-sources
    { source-name: (string-ascii 100) }
    {
        reference-count: uint,
        completion-correlation: uint,
        abandonment-correlation: uint,
        avg-tab-explosion: uint
    }
)

;; ==============================================
;; DATA VARIABLES
;; ==============================================

(define-data-var next-project-id uint u1)
(define-data-var next-explosion-id uint u1)
(define-data-var total-projects uint u0)
(define-data-var total-tab-explosions uint u0)
(define-data-var global-completion-rate uint u0)
(define-data-var most-addictive-tutorial (string-ascii 100) "")

;; ==============================================
;; PRIVATE FUNCTIONS
;; ==============================================

(define-private (calculate-explosion-severity (tabs-before uint) (tabs-after uint))
    (let ((explosion-size (- tabs-after tabs-before)))
        (if (>= explosion-size tab-threshold-terminal)
            u4 ;; Terminal explosion
            (if (>= explosion-size tab-threshold-critical)
                u3 ;; Critical explosion
                (if (>= explosion-size tab-threshold-severe)
                    u2 ;; Severe explosion
                    (if (>= explosion-size tab-threshold-mild)
                        u1 ;; Mild explosion
                        u0  ;; No explosion
                    )
                )
            )
        )
    )
)

(define-private (calculate-procrastination-score (tabs uint) (completion uint))
    (if (is-eq completion u0)
        (* tabs u2) ;; Double penalty for no progress
        (/ (* tabs u100) (+ completion u1)) ;; Inverse relationship with completion
    )
)

(define-private (update-user-stats (user principal) (project-completed bool))
    (let ((current-stats (default-to
        { total-projects: u0, completed-projects: u0, abandoned-projects: u0,
          total-tabs-opened: u0, highest-tab-count: u0, avg-completion-rate: u0,
          procrastination-level: u0, tutorial-addiction-score: u0 }
        (map-get? user-stats { user: user })
    )))
        (map-set user-stats { user: user }
            (merge current-stats {
                total-projects: (+ (get total-projects current-stats) u1),
                completed-projects: (if project-completed
                    (+ (get completed-projects current-stats) u1)
                    (get completed-projects current-stats)
                ),
                abandoned-projects: (if (not project-completed)
                    (+ (get abandoned-projects current-stats) u1)
                    (get abandoned-projects current-stats)
                )
            })
        )
    )
)

(define-private (is-valid-status (status uint))
    (and (>= status u0) (<= status u4))
)

(define-private (update-tutorial-popularity (tutorial (string-ascii 100)) (completed bool))
    (let ((current-data (default-to
        { reference-count: u0, completion-correlation: u0,
          abandonment-correlation: u0, avg-tab-explosion: u0 }
        (map-get? tutorial-sources { source-name: tutorial })
    )))
        (map-set tutorial-sources { source-name: tutorial }
            (merge current-data {
                reference-count: (+ (get reference-count current-data) u1),
                completion-correlation: (if completed
                    (+ (get completion-correlation current-data) u1)
                    (get completion-correlation current-data)
                ),
                abandonment-correlation: (if (not completed)
                    (+ (get abandonment-correlation current-data) u1)
                    (get abandonment-correlation current-data)
                )
            })
        )
    )
)

;; ==============================================
;; PUBLIC FUNCTIONS
;; ==============================================

;; Create a new weekend project tracking entry
(define-public (create-project (title (string-ascii 100)) (description (string-ascii 500)) (initial-tabs uint))
    (let (
        (project-id (var-get next-project-id))
        (timestamp burn-block-height)
    )
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (> initial-tabs u0) err-invalid-input)
        
        (map-set projects { project-id: project-id }
            {
                creator: tx-sender,
                title: title,
                description: description,
                initial-tabs: initial-tabs,
                current-tabs: initial-tabs,
                max-tabs-reached: initial-tabs,
                status: status-planned,
                created-at: timestamp,
                last-updated: timestamp,
                completion-percentage: u0,
                tutorial-sources: (list),
                procrastination-score: (calculate-procrastination-score initial-tabs u0)
            }
        )
        
        (var-set next-project-id (+ project-id u1))
        (var-set total-projects (+ (var-get total-projects) u1))
        (update-user-stats tx-sender false)
        
        (ok project-id)
    )
)

;; Record a tab explosion event
(define-public (record-tab-explosion (project-id uint) (new-tab-count uint) (trigger-tutorial (string-ascii 100)) (notes (string-ascii 200)))
    (let (
        (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (explosion-id (var-get next-explosion-id))
        (current-tabs (get current-tabs project))
        (severity (calculate-explosion-severity current-tabs new-tab-count))
        (timestamp burn-block-height)
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (> new-tab-count current-tabs) err-insufficient-tabs)
        (asserts! (< (get status project) status-completed) err-project-completed)
        
        ;; Record the explosion event
        (map-set tab-explosions { project-id: project-id, explosion-id: explosion-id }
            {
                timestamp: timestamp,
                tabs-before: current-tabs,
                tabs-after: new-tab-count,
                trigger-tutorial: trigger-tutorial,
                explosion-severity: severity,
                notes: notes
            }
        )
        
        ;; Update project with new tab count
        (map-set projects { project-id: project-id }
            (merge project {
                current-tabs: new-tab-count,
                max-tabs-reached: (if (> new-tab-count (get max-tabs-reached project))
                    new-tab-count
                    (get max-tabs-reached project)
                ),
                last-updated: timestamp,
                procrastination-score: (calculate-procrastination-score new-tab-count (get completion-percentage project))
            })
        )
        
        (var-set next-explosion-id (+ explosion-id u1))
        (var-set total-tab-explosions (+ (var-get total-tab-explosions) u1))
        (update-tutorial-popularity trigger-tutorial false)
        
        (ok explosion-id)
    )
)

;; Update project progress and completion status
(define-public (update-project-progress (project-id uint) (completion-percentage uint) (new-status uint))
    (let (
        (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (timestamp burn-block-height)
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (<= completion-percentage u100) err-invalid-input)
        (asserts! (is-valid-status new-status) err-invalid-input)
        
        (map-set projects { project-id: project-id }
            (merge project {
                completion-percentage: completion-percentage,
                status: new-status,
                last-updated: timestamp,
                procrastination-score: (calculate-procrastination-score (get current-tabs project) completion-percentage)
            })
        )
        
        ;; Update user stats if project is completed or abandoned
        (if (or (is-eq new-status status-completed) (is-eq new-status status-abandoned))
            (update-user-stats tx-sender (is-eq new-status status-completed))
            true
        )
        
        (ok true)
    )
)

;; Add tutorial sources to project
(define-public (add-tutorial-source (project-id uint) (tutorial-url (string-ascii 100)))
    (let (
        (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (current-sources (get tutorial-sources project))
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (> (len tutorial-url) u0) err-invalid-input)
        (asserts! (< (len current-sources) u20) err-invalid-input) ;; Max 20 sources
        
        (map-set projects { project-id: project-id }
            (merge project {
                tutorial-sources: (unwrap-panic (as-max-len? (append current-sources tutorial-url) u20)),
                last-updated: burn-block-height
            })
        )
        
        (update-tutorial-popularity tutorial-url false)
        (ok true)
    )
)

;; ==============================================
;; READ-ONLY FUNCTIONS
;; ==============================================

;; Get project details
(define-read-only (get-project (project-id uint))
    (map-get? projects { project-id: project-id })
)

;; Get tab explosion history for a project
(define-read-only (get-explosion-history (project-id uint))
    (map-get? tab-explosions { project-id: project-id, explosion-id: u1 })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats { user: user })
)

;; Get tutorial source popularity
(define-read-only (get-tutorial-popularity (source-name (string-ascii 100)))
    (map-get? tutorial-sources { source-name: source-name })
)

;; Get global statistics
(define-read-only (get-global-stats)
    {
        total-projects: (var-get total-projects),
        total-explosions: (var-get total-tab-explosions),
        completion-rate: (var-get global-completion-rate),
        most-addictive-tutorial: (var-get most-addictive-tutorial)
    }
)

;; Calculate procrastination level for a project
(define-read-only (calculate-project-procrastination (project-id uint))
    (match (map-get? projects { project-id: project-id })
        project (ok (get procrastination-score project))
        err-not-found
    )
)

;; Get projects by status
(define-read-only (get-projects-by-status (status uint))
    (begin
        (asserts! (is-valid-status status) err-invalid-input)
        (ok status) ;; Simplified for this implementation
    )
)

;; Check if user owns project
(define-read-only (is-project-owner (project-id uint) (user principal))
    (match (map-get? projects { project-id: project-id })
        project (ok (is-eq (get creator project) user))
        err-not-found
    )
)
