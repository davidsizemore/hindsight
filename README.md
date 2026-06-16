# Oblique Pauses

![Oblique Pauses App Screenshot](./assets/hindsight-hero2.jpg)

This MacOS app helps you rest your eyes following the 20/20/20 rule—reminding you to look away from your screen every 20 minutes for 20 seconds at something 20 feet away. Instead of a simple timer, it features Brian Eno's *Oblique Strategies*, offering prompts to shift your perspective and reset your focus. Give your eyes a break, and let your mind wander.

## Features

- Unobtrusive menu bar presence
- Regular break reminders
- Full-screen break that blocks every window, so the break can't be worked around
- Quitting is disabled while a break is on screen
- Automatically pauses while you're on a video or audio call (camera or microphone in use)
- Break modal featuring *Oblique Strategies*, with an optional Terminal style
- Launch at login option
- Pause/resume functionality

## Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 16.0 or later (for development)

## Installation

1. Clone the repository:
```bash
git clone https://github.com/davidsizemore/hindsight.git
```

2. Open the project in Xcode:
```bash
cd hindsight
open Hindsight.xcodeproj
```

3. Archive the project:
   - Select "Product > Archive" from the Xcode menu
   - In the Archives window, select the latest archive
   - Click "Distribute App"
   - Choose "Copy App" and select a location (like your Desktop)
   
4. Install the app:
   - Drag the exported "Oblique Pauses.app" to your Applications folder
   - Launch Oblique Pauses from your Applications folder

## Usage

- Click the menu bar icon to see your next break time
- Use the menu to pause/resume breaks
- When a break occurs, take a moment to reflect on the displayed strategy
- Click "RETURN" after the waiting period to dismiss the break

## Credits

The app uses Brian Eno's *Oblique Strategies* as prompts for reflection during breaks.
