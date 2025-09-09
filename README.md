# Decentralized Hotel Booking Platform

A blockchain-based hotel booking system enabling direct peer-to-peer accommodation reservations without intermediaries.

## Overview

This platform connects travelers directly with hotel owners through smart contracts, eliminating booking fees and providing transparent, trustless reservations.

## Architecture

### Hotel Registry Contract
- Hotel registration and verification
- Room management and pricing
- Owner identity and reputation tracking
- Hotel metadata and amenities

### Room Inventory Contract  
- Real-time availability management
- Booking creation and confirmation
- Payment processing and escrow
- Review and rating system

## Key Features

- **Direct Bookings**: No intermediary booking fees
- **Smart Escrow**: Automated payment release upon check-in
- **Reputation System**: Reviews and ratings for hotels and guests
- **Real-time Availability**: Instant booking confirmations
- **Dispute Resolution**: Decentralized arbitration system

## Benefits

### For Hotels
- Eliminate booking platform commissions
- Direct guest relationships
- Transparent pricing control
- Instant payment settlement

### For Travelers  
- Lower booking costs
- Transparent pricing
- Secure payment escrow
- Direct communication with hotels

## Smart Contract Functions

### Hotel Registry
- `register-hotel(name, location, amenities)` - Register new hotel
- `update-hotel-info(hotel-id, info)` - Update hotel details
- `verify-hotel(hotel-id)` - Admin verification
- `get-hotel-info(hotel-id)` - Retrieve hotel data

### Room Inventory
- `add-room(hotel-id, room-type, price)` - Add room to inventory
- `book-room(hotel-id, room-id, dates)` - Create booking
- `confirm-checkin(booking-id)` - Confirm guest arrival
- `submit-review(booking-id, rating)` - Submit stay review

## Usage

```clarity
;; Register hotel
(contract-call? .hotel-registry register-hotel 
  "Grand Plaza Hotel" 
  "New York, NY" 
  (list "wifi" "pool" "gym"))

;; Add room inventory
(contract-call? .room-inventory add-room 
  u1 "deluxe-suite" u150)

;; Book room
(contract-call? .room-inventory book-room 
  u1 u1 {check-in: u20250915, check-out: u20250917})
```

## Security

- Multi-signature escrow for high-value bookings
- Time-locked payment release
- Reputation-based fraud prevention
- Automated dispute resolution

## Deployment

```bash
clarinet check
clarinet test
clarinet deploy --testnet
```

---

*Democratizing travel through decentralized accommodation booking.*
