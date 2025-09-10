# Blockchain-Verified Fair Trade Coffee Supply Chain

A transparent, blockchain-based system for tracking coffee from farm to cup while ensuring fair compensation for farmers. This system enables certification, supply chain transparency, and direct farmer rewards through smart contracts.

## Overview

This project comprises two core smart contracts:

1. Coffee Passport Smart Contract (`coffee-passport.clar`)
   - Purpose: Create digital identities for coffee batches, tracking their journey through the supply chain
   - Features: Batch registration, quality certifications, supply chain event logging, fair trade verification, and authenticity tracking

2. Farmer Rewards Smart Contract (`farmer-rewards.clar`)
   - Purpose: Manage fair trade premiums and direct farmer compensation
   - Features: Premium distribution, farmer registration, reward calculation based on quality and quantity, and transparent payment tracking

## Architecture

- No cross-contract calls: Both contracts operate independently to maintain modularity
- Supply chain flow (conceptual):
  - Farmers register and create coffee batch passports
  - Quality assessors verify fair trade compliance
  - Supply chain participants log batch movements
  - Premiums and rewards are distributed based on verified sales

## Development

- Framework: Clarinet
- Contracts: Clarity (.clar)
- Commands:
  - Create contracts: `clarinet contract new <name>`
  - Check syntax: `clarinet check`

## Repository Structure

- contracts/
- tests/
- settings/
- Clarinet.toml
- README.md

## Goals

- Transparent coffee supply chain tracking from farm to consumer
- Direct farmer rewards and fair trade premium distribution
- Immutable quality and authenticity verification
- Community-driven certification and compliance monitoring

## Impact

- Empowers smallholder coffee farmers with direct access to fair trade premiums
- Provides consumers with verifiable supply chain transparency
- Reduces intermediary exploitation through blockchain-based direct payments
- Creates auditable records for fair trade certification compliance
