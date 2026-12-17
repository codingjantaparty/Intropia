# Gulabpur City Rush

A desktop WebGL driving sandbox with a Node.js WebSocket server. Run npm ci once on a new machine with Node 22 or later, then npm start. Open http://127.0.0.1:3077 in Chrome or Edge. Each tab joins as a separate player.

For a shared session on trusted Wi-Fi, double-click Host-LAN.cmd. All players including the host should open the same Wi-Fi address printed in that window using port 3078. Allow private network access if Windows prompts. Close that window to stop hosting. The server has no authentication or encryption. Keep it off public networks.

Drive with W/S, steer with A/D, brake with Space. Start braking about 10 metres before the first diamond and turn left for Moti Bazaar. Reach each yellow ring by car. Each pair of checkpoints pays ₹500. Compare earnings with friends. Progress lasts until disconnect. E exits at low speed or re-enters your nearby car. Shift sprints on foot. H honks. R returns to spawn.

Traffic and people are scenery. Vehicles can pass through one another. The minimap points north and shows a suggested turn, which may cross buildings after a detour. Streets form a grid, with invisible limits around the outer roads.

Run npm test for simulation tests. With the local server running and no other players connected, run npx playwright install chromium then node smoke.js for the two-tab check. CHROME_PATH optionally selects a local Chromium binary.
