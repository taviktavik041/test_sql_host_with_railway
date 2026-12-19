-- CreateTable
CREATE TABLE `routes` (
    `route_id` INTEGER NOT NULL AUTO_INCREMENT,
    `route_name` VARCHAR(150) NOT NULL,
    `start_location` VARCHAR(100) NOT NULL,
    `end_location` VARCHAR(100) NOT NULL,
    `created_at` TIMESTAMP(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),

    PRIMARY KEY (`route_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `shuttles` (
    `shuttle_id` INTEGER NOT NULL AUTO_INCREMENT,
    `plate_number` VARCHAR(30) NOT NULL,
    `total_capacity` INTEGER NOT NULL,
    `shuttle_status` ENUM('ACTIVE', 'MAINTENANCE', 'INACTIVE') NOT NULL DEFAULT 'ACTIVE',
    `created_at` TIMESTAMP(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),

    UNIQUE INDEX `uq_shuttles_plate`(`plate_number`),
    PRIMARY KEY (`shuttle_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `trips` (
    `trip_id` INTEGER NOT NULL AUTO_INCREMENT,
    `route_id` INTEGER NOT NULL,
    `shuttle_id` INTEGER NOT NULL,
    `departure_time` DATETIME(0) NOT NULL,
    `remaining_seats` INTEGER NOT NULL,
    `trip_status` ENUM('SCHEDULED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED') NOT NULL DEFAULT 'SCHEDULED',
    `created_at` TIMESTAMP(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),

    INDEX `fk_trips_route`(`route_id`),
    INDEX `fk_trips_shuttle`(`shuttle_id`),
    INDEX `idx_trips_departure_time`(`departure_time`),
    INDEX `idx_trips_status_departure`(`trip_status`, `departure_time`),
    PRIMARY KEY (`trip_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `reservations` (
    `reservation_id` INTEGER NOT NULL AUTO_INCREMENT,
    `trip_id` INTEGER NOT NULL,
    `passenger_name` VARCHAR(120) NOT NULL,
    `seat_number` INTEGER NOT NULL,
    `reservation_time` DATETIME(0) NOT NULL DEFAULT CURRENT_TIMESTAMP(0),
    `reservation_status` ENUM('CONFIRMED', 'CANCELLED') NOT NULL DEFAULT 'CONFIRMED',

    INDEX `idx_reservations_passenger`(`passenger_name`),
    UNIQUE INDEX `uq_reservations_trip_seat`(`trip_id`, `seat_number`),
    PRIMARY KEY (`reservation_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `trip_lookup_cache` (
    `trip_id` INTEGER NOT NULL,
    `route_name` VARCHAR(150) NULL,
    `departure_time` DATETIME(0) NULL,
    `cached_at` DATETIME(0) NULL,
    `expires_at` DATETIME(0) NULL,

    PRIMARY KEY (`trip_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `sim_endpoints` (
    `endpoint_code` VARCHAR(2) NOT NULL,
    `endpoint_role` VARCHAR(12) NOT NULL,
    `is_available` BOOLEAN NOT NULL DEFAULT true,

    PRIMARY KEY (`endpoint_code`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `sim_read_log` (
    `log_id` INTEGER NOT NULL AUTO_INCREMENT,
    `test_round` INTEGER NOT NULL,
    `read_seq` INTEGER NOT NULL,
    `op_type` ENUM('READ', 'WRITE') NOT NULL,
    `endpoint_requested` VARCHAR(2) NOT NULL,
    `endpoint_served` VARCHAR(2) NOT NULL,
    `trip_id_read` INTEGER NULL,
    `note` VARCHAR(120) NOT NULL,
    `logged_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    PRIMARY KEY (`log_id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `trips` ADD CONSTRAINT `fk_trips_route` FOREIGN KEY (`route_id`) REFERENCES `routes`(`route_id`) ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `trips` ADD CONSTRAINT `fk_trips_shuttle` FOREIGN KEY (`shuttle_id`) REFERENCES `shuttles`(`shuttle_id`) ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `reservations` ADD CONSTRAINT `fk_reservations_trip` FOREIGN KEY (`trip_id`) REFERENCES `trips`(`trip_id`) ON DELETE RESTRICT ON UPDATE CASCADE;

