;; Garage Craft Supply Fossil Record
;; Archives half-finished woodworking projects alongside their accompanying tools bought for 'this one project'
;; Maintains a permanent record of physical project artifacts and tool acquisition patterns

;; ==============================================
;; CONSTANTS
;; ==============================================

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-project-completed (err u203))
(define-constant err-insufficient-funds (err u204))
(define-constant err-tool-exists (err u205))

;; Project completion levels
(define-constant completion-not-started u0)
(define-constant completion-materials-bought u1)
(define-constant completion-tools-acquired u2)
(define-constant completion-partially-built u3)
(define-constant completion-mostly-done u4)
(define-constant completion-finished u5)
(define-constant completion-abandoned u6)

;; Tool categories
(define-constant category-hand-tools u1)
(define-constant category-power-tools u2)
(define-constant category-measuring u3)
(define-constant category-safety u4)
(define-constant category-specialized u5)

;; Cost thresholds for financial regret levels
(define-constant cost-threshold-impulse u50)
(define-constant cost-threshold-considered u200)
(define-constant cost-threshold-investment u500)
(define-constant cost-threshold-regret u1000)

;; ==============================================
;; DATA STRUCTURES
;; ==============================================

;; Main craft project tracking
(define-map craft-projects
    { project-id: uint }
    {
        creator: principal,
        project-name: (string-ascii 100),
        project-type: (string-ascii 50),
        description: (string-ascii 500),
        estimated-cost: uint,
        actual-cost: uint,
        completion-level: uint,
        start-date: uint,
        last-worked-on: uint,
        abandonment-date: uint,
        storage-location: (string-ascii 100),
        space-consumed: uint, ;; Square feet
        regret-level: uint,
        lessons-learned: (string-ascii 300)
    }
)

;; Tool acquisition tracking
(define-map tool-purchases
    { project-id: uint, tool-id: uint }
    {
        tool-name: (string-ascii 100),
        tool-category: uint,
        purchase-cost: uint,
        purchase-date: uint,
        justification: (string-ascii 200),
        times-used: uint,
        cost-per-use: uint,
        current-condition: uint, ;; 1-10 scale
        storage-location: (string-ascii 100),
        resale-value: uint
    }
)

;; Material waste tracking
(define-map material-waste
    { project-id: uint, material-id: uint }
    {
        material-name: (string-ascii 100),
        quantity-purchased: uint,
        quantity-used: uint,
        quantity-wasted: uint,
        cost-per-unit: uint,
        waste-reason: (string-ascii 200),
        disposal-method: (string-ascii 100)
    }
)

;; User project statistics
(define-map user-craft-stats
    { user: principal }
    {
        total-projects: uint,
        completed-projects: uint,
        abandoned-projects: uint,
        total-spent: uint,
        total-tools-bought: uint,
        average-completion-rate: uint,
        most-expensive-failure: uint,
        garage-space-consumed: uint,
        financial-regret-score: uint
    }
)

;; Tool popularity and effectiveness tracking
(define-map tool-effectiveness
    { tool-name: (string-ascii 100) }
    {
        purchase-frequency: uint,
        average-usage: uint,
        project-completion-correlation: uint,
        buyer-satisfaction: uint,
        abandonment-correlation: uint
    }
)

;; ==============================================
;; DATA VARIABLES
;; ==============================================

(define-data-var next-project-id uint u1)
(define-data-var next-tool-id uint u1)
(define-data-var next-material-id uint u1)
(define-data-var total-projects uint u0)
(define-data-var total-money-wasted uint u0)
(define-data-var most-wasteful-tool (string-ascii 100) "")
(define-data-var global-completion-rate uint u0)

;; ==============================================
;; PRIVATE FUNCTIONS
;; ==============================================

(define-private (calculate-regret-level (estimated-cost uint) (actual-cost uint) (completion uint))
    (let (
        (cost-overrun (if (> actual-cost estimated-cost) 
                        (- actual-cost estimated-cost) 
                        u0))
        (completion-penalty (if (< completion completion-finished)
                            (* (- completion-finished completion) u10)
                            u0))
    )
        (+ cost-overrun completion-penalty)
    )
)

(define-private (calculate-cost-per-use (purchase-cost uint) (times-used uint))
    (if (is-eq times-used u0)
        purchase-cost ;; Infinite cost per use
        (/ purchase-cost times-used)
    )
)

(define-private (is-valid-completion-level (level uint))
    (and (>= level completion-not-started) (<= level completion-abandoned))
)

(define-private (is-valid-tool-category (category uint))
    (and (>= category category-hand-tools) (<= category category-specialized))
)

(define-private (update-user-craft-stats (user principal) (project-cost uint) (completed bool))
    (let ((current-stats (default-to
        { total-projects: u0, completed-projects: u0, abandoned-projects: u0,
          total-spent: u0, total-tools-bought: u0, average-completion-rate: u0,
          most-expensive-failure: u0, garage-space-consumed: u0, financial-regret-score: u0 }
        (map-get? user-craft-stats { user: user })
    )))
        (map-set user-craft-stats { user: user }
            (merge current-stats {
                total-projects: (+ (get total-projects current-stats) u1),
                completed-projects: (if completed
                    (+ (get completed-projects current-stats) u1)
                    (get completed-projects current-stats)
                ),
                abandoned-projects: (if (not completed)
                    (+ (get abandoned-projects current-stats) u1)
                    (get abandoned-projects current-stats)
                ),
                total-spent: (+ (get total-spent current-stats) project-cost)
            })
        )
    )
)

(define-private (update-tool-effectiveness (tool-name (string-ascii 100)) (usage-count uint) (project-completed bool))
    (let ((current-data (default-to
        { purchase-frequency: u0, average-usage: u0, project-completion-correlation: u0,
          buyer-satisfaction: u0, abandonment-correlation: u0 }
        (map-get? tool-effectiveness { tool-name: tool-name })
    )))
        (map-set tool-effectiveness { tool-name: tool-name }
            (merge current-data {
                purchase-frequency: (+ (get purchase-frequency current-data) u1),
                average-usage: (/ (+ (* (get average-usage current-data) 
                                     (get purchase-frequency current-data)) usage-count) 
                                 (+ (get purchase-frequency current-data) u1)),
                project-completion-correlation: (if project-completed
                    (+ (get project-completion-correlation current-data) u1)
                    (get project-completion-correlation current-data)
                ),
                abandonment-correlation: (if (not project-completed)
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

;; Create a new craft project record
(define-public (create-craft-project (project-name (string-ascii 100)) (project-type (string-ascii 50)) 
                                   (description (string-ascii 500)) (estimated-cost uint) (storage-location (string-ascii 100)))
    (let (
        (project-id (var-get next-project-id))
        (timestamp burn-block-height)
    )
        (asserts! (> (len project-name) u0) err-invalid-input)
        (asserts! (> estimated-cost u0) err-invalid-input)
        
        (map-set craft-projects { project-id: project-id }
            {
                creator: tx-sender,
                project-name: project-name,
                project-type: project-type,
                description: description,
                estimated-cost: estimated-cost,
                actual-cost: u0,
                completion-level: completion-not-started,
                start-date: timestamp,
                last-worked-on: timestamp,
                abandonment-date: u0,
                storage-location: storage-location,
                space-consumed: u0,
                regret-level: u0,
                lessons-learned: ""
            }
        )
        
        (var-set next-project-id (+ project-id u1))
        (var-set total-projects (+ (var-get total-projects) u1))
        
        (ok project-id)
    )
)

;; Record tool purchase for a project
(define-public (record-tool-purchase (project-id uint) (tool-name (string-ascii 100)) (tool-category uint) 
                                    (purchase-cost uint) (justification (string-ascii 200)) (storage-location (string-ascii 100)))
    (let (
        (project (unwrap! (map-get? craft-projects { project-id: project-id }) err-not-found))
        (tool-id (var-get next-tool-id))
        (timestamp burn-block-height)
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (is-valid-tool-category tool-category) err-invalid-input)
        (asserts! (> purchase-cost u0) err-invalid-input)
        (asserts! (< (get completion-level project) completion-abandoned) err-project-completed)
        
        (map-set tool-purchases { project-id: project-id, tool-id: tool-id }
            {
                tool-name: tool-name,
                tool-category: tool-category,
                purchase-cost: purchase-cost,
                purchase-date: timestamp,
                justification: justification,
                times-used: u0,
                cost-per-use: purchase-cost, ;; Initially infinite
                current-condition: u10, ;; Brand new
                storage-location: storage-location,
                resale-value: (/ (* purchase-cost u7) u10) ;; Assume 70% initial resale
            }
        )
        
        ;; Update project actual cost
        (map-set craft-projects { project-id: project-id }
            (merge project {
                actual-cost: (+ (get actual-cost project) purchase-cost),
                last-worked-on: timestamp
            })
        )
        
        (var-set next-tool-id (+ tool-id u1))
        (update-tool-effectiveness tool-name u0 false)
        
        (ok tool-id)
    )
)

;; Update tool usage statistics
(define-public (update-tool-usage (project-id uint) (tool-id uint) (times-used uint) (current-condition uint))
    (let (
        (project (unwrap! (map-get? craft-projects { project-id: project-id }) err-not-found))
        (tool (unwrap! (map-get? tool-purchases { project-id: project-id, tool-id: tool-id }) err-not-found))
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (and (>= current-condition u1) (<= current-condition u10)) err-invalid-input)
        
        (map-set tool-purchases { project-id: project-id, tool-id: tool-id }
            (merge tool {
                times-used: times-used,
                cost-per-use: (calculate-cost-per-use (get purchase-cost tool) times-used),
                current-condition: current-condition,
                resale-value: (/ (* (get purchase-cost tool) current-condition) u20) ;; Condition affects resale
            })
        )
        
        (update-tool-effectiveness (get tool-name tool) times-used false)
        (ok true)
    )
)

;; Update project progress and completion
(define-public (update-project-progress (project-id uint) (completion-level uint) (space-consumed uint) 
                                       (lessons-learned (string-ascii 300)))
    (let (
        (project (unwrap! (map-get? craft-projects { project-id: project-id }) err-not-found))
        (timestamp burn-block-height)
        (is-completed (is-eq completion-level completion-finished))
        (is-abandoned (is-eq completion-level completion-abandoned))
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (is-valid-completion-level completion-level) err-invalid-input)
        
        (map-set craft-projects { project-id: project-id }
            (merge project {
                completion-level: completion-level,
                space-consumed: space-consumed,
                last-worked-on: (if (not is-abandoned) timestamp (get last-worked-on project)),
                abandonment-date: (if is-abandoned timestamp u0),
                regret-level: (calculate-regret-level (get estimated-cost project) (get actual-cost project) completion-level),
                lessons-learned: lessons-learned
            })
        )
        
        ;; Update user stats if project is completed or abandoned
        (if (or is-completed is-abandoned)
            (update-user-craft-stats tx-sender (get actual-cost project) is-completed)
            true
        )
        
        (ok true)
    )
)

;; Record material waste
(define-public (record-material-waste (project-id uint) (material-name (string-ascii 100)) 
                                    (quantity-purchased uint) (quantity-used uint) (cost-per-unit uint) 
                                    (waste-reason (string-ascii 200)))
    (let (
        (project (unwrap! (map-get? craft-projects { project-id: project-id }) err-not-found))
        (material-id (var-get next-material-id))
        (quantity-wasted (if (> quantity-purchased quantity-used) 
                           (- quantity-purchased quantity-used) 
                           u0))
    )
        (asserts! (is-eq (get creator project) tx-sender) err-owner-only)
        (asserts! (>= quantity-purchased quantity-used) err-invalid-input)
        
        (map-set material-waste { project-id: project-id, material-id: material-id }
            {
                material-name: material-name,
                quantity-purchased: quantity-purchased,
                quantity-used: quantity-used,
                quantity-wasted: quantity-wasted,
                cost-per-unit: cost-per-unit,
                waste-reason: waste-reason,
                disposal-method: ""
            }
        )
        
        (var-set next-material-id (+ material-id u1))
        (var-set total-money-wasted (+ (var-get total-money-wasted) (* quantity-wasted cost-per-unit)))
        
        (ok material-id)
    )
)

;; ==============================================
;; READ-ONLY FUNCTIONS
;; ==============================================

;; Get craft project details
(define-read-only (get-craft-project (project-id uint))
    (map-get? craft-projects { project-id: project-id })
)

;; Get tool purchase details
(define-read-only (get-tool-purchase (project-id uint) (tool-id uint))
    (map-get? tool-purchases { project-id: project-id, tool-id: tool-id })
)

;; Get material waste details
(define-read-only (get-material-waste (project-id uint) (material-id uint))
    (map-get? material-waste { project-id: project-id, material-id: material-id })
)

;; Get user craft statistics
(define-read-only (get-user-craft-stats (user principal))
    (map-get? user-craft-stats { user: user })
)

;; Get tool effectiveness data
(define-read-only (get-tool-effectiveness (tool-name (string-ascii 100)))
    (map-get? tool-effectiveness { tool-name: tool-name })
)

;; Calculate total project cost including tools and materials
(define-read-only (calculate-total-project-cost (project-id uint))
    (match (map-get? craft-projects { project-id: project-id })
        project (ok (get actual-cost project))
        err-not-found
    )
)

;; Get global craft statistics
(define-read-only (get-global-craft-stats)
    {
        total-projects: (var-get total-projects),
        total-money-wasted: (var-get total-money-wasted),
        completion-rate: (var-get global-completion-rate),
        most-wasteful-tool: (var-get most-wasteful-tool)
    }
)

;; Calculate regret score for a project
(define-read-only (calculate-project-regret (project-id uint))
    (match (map-get? craft-projects { project-id: project-id })
        project (ok (get regret-level project))
        err-not-found
    )
)

;; Check if user owns project
(define-read-only (is-craft-project-owner (project-id uint) (user principal))
    (match (map-get? craft-projects { project-id: project-id })
        project (ok (is-eq (get creator project) user))
        err-not-found
    )
)

;; Get projects by completion level
(define-read-only (get-projects-by-completion (completion-level uint))
    (begin
        (asserts! (is-valid-completion-level completion-level) err-invalid-input)
        (ok completion-level) ;; Simplified for this implementation
    )
)
