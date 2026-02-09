# Meeting-That-Could-Have-Been-An-Email-Detector

## Overview

The Meeting-That-Could-Have-Been-An-Email-Detector is an AI-powered blockchain-based system built on the Stacks blockchain using Clarity smart contracts. This system analyzes calendar invites and meeting metadata to predict which meetings will waste everyone's time, helping teams optimize their productivity and reduce unnecessary synchronous communication.

## Problem Statement

In modern workplaces, countless hours are lost to meetings that provide little value. Meetings without clear agendas, excessive attendee lists, or poorly defined end times often spiral into unproductive discussions. This system aims to identify these red flags before meetings occur, allowing teams to make informed decisions about their time allocation.

## System Architecture

The system consists of two core smart contracts:

### 1. No-Agenda Red Flag Scorer Contract
This contract evaluates meeting invites and assigns risk levels based on common indicators of unproductive meetings:
- Missing or vague objectives
- Excessive number of attendees
- Lack of defined end times
- Insufficient preparation time
- Recurring patterns of problematic meetings

### 2. Productivity Loss Aggregator Contract
This contract tracks and calculates the cumulative impact of unproductive meetings:
- Calculates developer hours lost to "quick syncs" that extend beyond their scheduled time
- Aggregates productivity metrics across teams and time periods
- Tracks patterns of meetings that frequently overrun or lack outcomes
- Provides data-driven insights for meeting culture improvement

## Key Features

- **Risk Assessment**: Automated scoring of meeting invites based on multiple criteria
- **Historical Tracking**: Maintains records of meeting patterns and outcomes
- **Team Metrics**: Aggregates productivity loss data across teams
- **Transparency**: All assessments and calculations are recorded on the blockchain
- **Immutable Audit Trail**: Complete history of meeting evaluations and productivity impacts

## Technical Implementation

Built using:
- **Blockchain**: Stacks blockchain
- **Smart Contract Language**: Clarity
- **Development Tool**: Clarinet

The contracts use Clarity's built-in data structures and functions to ensure secure, reliable, and transparent operations without requiring cross-contract calls or trait implementations.

## Use Cases

1. **Pre-Meeting Analysis**: Automatically score meeting invites before they're accepted
2. **Team Productivity Reporting**: Generate reports on time lost to unproductive meetings
3. **Meeting Culture Improvement**: Identify patterns and implement data-driven policy changes
4. **Resource Optimization**: Help managers make informed decisions about meeting necessity
5. **Developer Protection**: Flag meetings that interrupt deep work without clear justification

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm (for testing)
- Stacks wallet (for mainnet deployment)

### Installation

```bash
# Clone the repository
git clone https://github.com/zarahlokogoma-ux/Meeting-That-Could-Have-Been-An-Email-Detector.git

# Navigate to the project directory
cd Meeting-That-Could-Have-Been-An-Email-Detector

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Contract Deployment

```bash
# Deploy to devnet
clarinet deploy --devnet

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Interactions

### No-Agenda Red Flag Scorer
```clarity
;; Score a meeting invite
(contract-call? .no-agenda-red-flag-scorer score-meeting 
  meeting-id 
  has-agenda 
  attendee-count 
  has-end-time 
  prep-time-hours)

;; Get meeting risk score
(contract-call? .no-agenda-red-flag-scorer get-meeting-score meeting-id)
```

### Productivity Loss Aggregator
```clarity
;; Record productivity loss
(contract-call? .productivity-loss-aggregator record-loss 
  meeting-id 
  scheduled-minutes 
  actual-minutes 
  attendee-count)

;; Get total productivity loss
(contract-call? .productivity-loss-aggregator get-total-loss)
```

## Data Privacy

All meeting data stored on-chain is anonymized and aggregated. No personally identifiable information or sensitive meeting content is recorded in the contracts.

## Future Enhancements

- Integration with popular calendar platforms (Google Calendar, Outlook)
- Machine learning model training from historical data
- Recommendation engine for optimal meeting schedules
- Slack/Teams bot for real-time meeting analysis
- Dashboard for visualization of productivity metrics

## Contributing

Contributions are welcome! Please feel free to submit pull requests or open issues for bugs and feature requests.

## License

MIT License

## Contact

For questions or support, please open an issue on GitHub.

---

**Note**: This is a blockchain-based system designed to promote transparency and accountability in meeting culture. All data is immutable and publicly verifiable on the Stacks blockchain.
