// Written by scripts/draw-part-icons.js: change the drawing there, not here.
import CoreGraphics

extension PartIcon {
    static let drawn: [PartIcon: [Part]] = [
        .page: pageParts,
        .chat: chatParts,
        .note: noteParts,
        .repeat: repeatParts,
        .task: taskParts,
        .easel: easelParts,
        .add: addParts,
    ]

    /// Strokes on a 16 x 16 grid.
    static let glyphs: [PartIcon: String] = [
        .page: "M4 2.8H12Q14 2.8 14 4.8V11.2Q14 13.2 12 13.2H4Q2 13.2 2 11.2V4.8Q2 2.8 4 2.8M6.4 3V13M9 6.4H11.4",
        .chat: "M7.6 3.9Q7.6 2 9.6 2H12.4Q14.4 2 14.4 4V6Q14.4 7.8 13.3 8.2M3.7 5.6H8.7Q10.7 5.6 10.7 7.6V9.6Q10.7 11.6 8.7 11.6H6.2L3.5 14V11.6Q1.7 11.4 1.7 9.6V7.6Q1.7 5.6 3.7 5.6",
        .note: "M12 5.4V4.7Q12 3.2 10.5 3.2H4Q2.5 3.2 2.5 4.7V12.3Q2.5 13.8 4 13.8H6M5.2 1.8V4.3M9.2 1.8V4.3M5.2 7.4H8.2M8.4 13.9L8.9 11.6L12.9 7.6L14.6 9.3L10.6 13.3Z",
        .repeat: "M8 4C10.82 4 13.1 6.28 13.1 9.1C13.1 11.92 10.82 14.2 8 14.2C5.18 14.2 2.9 11.92 2.9 9.1C2.9 6.28 5.18 4 8 4ZM8 6.6V9.2L9.8 10.2M1.8 4.6Q2 2.4 4.4 1.9M14.2 4.6Q14 2.4 11.6 1.9",
        .task: "M5 4.6H11Q13.2 4.6 13.2 6.8V11.2Q13.2 13.4 11 13.4H5Q2.8 13.4 2.8 11.2V6.8Q2.8 4.6 5 4.6M8 4.4V2.2M1 8.2V9.8M15 8.2V9.8M5.6 9.2L7.3 10.9L10.5 7.5",
        .easel: "M3.4 3.6H12.6Q13.6 3.6 13.6 4.6V9.8Q13.6 10.8 12.6 10.8H3.4Q2.4 10.8 2.4 9.8V4.6Q2.4 3.6 3.4 3.6M8 3.5V1.8M5 11L3.6 14.2M11 11L12.4 14.2M5.2 8.2Q6.4 5 7.8 7.2Q9.2 9.4 10.8 6.6",
        .add: "M6.4 13.2H4Q2 13.2 2 11.2V4.8Q2 2.8 4 2.8H12Q14 2.8 14 4.8V6.2M8 2.9V6.2M11.4 8.6V14M8.7 11.3H14.1",
    ]

    private static let pageParts: [Part] = [
        Part(name: "window", casts: true, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="7" x2="0" y2="41">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="w">
            <path d="M13.43 7H46.57C52.47 7 55 9.53 55 15.43V32.57C55 38.47 52.47 41 46.57 41H13.43C7.53 41 5 38.47 5 32.57V15.43C5 9.53 7.53 7 13.43 7Z"/>
            </clipPath>
            </defs>
            <g transform="rotate(-3 30 24)">
            <path d="M13.43 7H46.57C52.47 7 55 9.53 55 15.43V32.57C55 38.47 52.47 41 46.57 41H13.43C7.53 41 5 38.47 5 32.57V15.43C5 9.53 7.53 7 13.43 7Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M13.43 7H46.57C52.47 7 55 9.53 55 15.43V32.57C55 38.47 52.47 41 46.57 41H13.43C7.53 41 5 38.47 5 32.57V15.43C5 9.53 7.53 7 13.43 7Z" fill="url(#m)"/>
            <g clip-path="url(#w)">
            <path d="M13.43 7H46.57C52.47 7 55 9.53 55 15.43V32.57C55 38.47 52.47 41 46.57 41H13.43C7.53 41 5 38.47 5 32.57V15.43C5 9.53 7.53 7 13.43 7Z" transform="translate(0 .4)" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width=".8"/>
            </g>
            <g fill="#fff" fill-opacity=".8">
            <circle cx="8.9" cy="11.2" r="1"/>
            <circle cx="12" cy="11.2" r="1"/>
            <circle cx="15.1" cy="11.2" r="1"/>
            </g>
            <circle cx="9.5" cy="22.3" r=".85" fill="#fff" fill-opacity=".85"/>
            <rect x="11" y="21.82" width="4.6" height="0.95" rx="0.47" fill="#fff" fill-opacity="0.62"/>
            <circle cx="9.5" cy="26.4" r=".85" fill="#fff" fill-opacity=".85"/>
            <rect x="11" y="25.92" width="3.2" height="0.95" rx="0.47" fill="#fff" fill-opacity="0.62"/>
            <path d="M24.31 9.2H47.09C51.09 9.2 52.8 10.91 52.8 14.91V33.09C52.8 37.09 51.09 38.8 47.09 38.8H24.31C20.31 38.8 18.6 37.09 18.6 33.09V14.91C18.6 10.91 20.31 9.2 24.31 9.2Z" transform="translate(0 .5)" fill="#000" fill-opacity=".14"/>
            <path d="M24.31 9.2H47.09C51.09 9.2 52.8 10.91 52.8 14.91V33.09C52.8 37.09 51.09 38.8 47.09 38.8H24.31C20.31 38.8 18.6 37.09 18.6 33.09V14.91C18.6 10.91 20.31 9.2 24.31 9.2Z" fill="#fffefc"/>
            </g>
            """#),
        Part(name: "tab", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <g transform="rotate(-3 30 24)">
            <rect x="7.4" y="15.3" width="9" height="4" rx="1.4" fill="#fff" fill-opacity=".92"/>
            <circle cx="9.5" cy="17.3" r=".85" fill="{lo}"/>
            <rect x="11" y="16.85" width="4" height="0.95" rx="0.47" fill="{deep}" fill-opacity="0.6"/>
            </g>
            """#),
        Part(name: "sheet", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <clipPath id="f">
            <path d="M24.31 9.2H47.09C51.09 9.2 52.8 10.91 52.8 14.91V33.09C52.8 37.09 51.09 38.8 47.09 38.8H24.31C20.31 38.8 18.6 37.09 18.6 33.09V14.91C18.6 10.91 20.31 9.2 24.31 9.2Z"/>
            </clipPath>
            <linearGradient id="sky" gradientUnits="userSpaceOnUse" x1="0" y1="9" x2="0" y2="24">
            <stop offset="0" stop-color="{pale2}"/>
            <stop offset="1" stop-color="{pale}"/>
            </linearGradient>
            </defs>
            <g transform="rotate(-3 30 24)">
            <g clip-path="url(#f)">
            <rect x="18" y="9" width="36" height="14.6" fill="url(#sky)"/>
            <circle cx="45.4" cy="14.6" r="2.5" fill="#fff"/>
            <path d="M17 23.6V20.4C22 15.6 26 15.2 30 18.4C33 20.8 35.5 21.8 38 20.2C42.5 17.3 48 17.6 54 21.6V23.6Z" fill="{main}"/>
            <rect x="22" y="26.6" width="19" height="2.1" rx="1.05" fill="#33302c"/>
            <rect x="22" y="30.9" width="26.5" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="22" y="33.4" width="24" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="22" y="35.9" width="14" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            </g>
            </g>
            """#),
    ]

    private static let chatParts: [Part] = [
        Part(name: "answer", casts: true, pivot: CGPoint(x: 50, y: 26), body: #"""
            <defs>
            <linearGradient id="p" gradientUnits="userSpaceOnUse" x1="0" y1="5" x2="0" y2="24">
            <stop offset="0" stop-color="{pale}"/>
            <stop offset="1" stop-color="{pale2}"/>
            </linearGradient>
            </defs>
            <g transform="rotate(3 38 14)">
            <path d="M43.75 5H33.75C27.27 5 24.5 7.78 24.5 14.25V14.25C24.5 20.73 27.27 23.5 33.75 23.5H41C43.2 26.5 47.4 28.5 51.4 28.2C52 28.1 52 27.5 51.5 27.2C49.7 26.1 48.9 24.4 48.8 22.6C52.09 20.46 53 17.42 53 14.25V14.25C53 7.78 50.23 5 43.75 5Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M43.75 5H33.75C27.27 5 24.5 7.78 24.5 14.25V14.25C24.5 20.73 27.27 23.5 33.75 23.5H41C43.2 26.5 47.4 28.5 51.4 28.2C52 28.1 52 27.5 51.5 27.2C49.7 26.1 48.9 24.4 48.8 22.6C52.09 20.46 53 17.42 53 14.25V14.25C53 7.78 50.23 5 43.75 5Z" fill="url(#p)"/>
            <path d="M43.75 5H33.75C27.27 5 24.5 7.78 24.5 14.25V14.25C24.5 20.73 27.27 23.5 33.75 23.5H41C43.2 26.5 47.4 28.5 51.4 28.2C52 28.1 52 27.5 51.5 27.2C49.7 26.1 48.9 24.4 48.8 22.6C52.09 20.46 53 17.42 53 14.25V14.25C53 7.78 50.23 5 43.75 5Z" fill="none" stroke="#000" stroke-opacity=".07" stroke-width=".4"/>
            <rect x="31.5" y="9.7" width="15.5" height="1.6" rx="0.8" fill="{deep}" fill-opacity="0.8"/>
            <rect x="42.8" y="13.5" width="6" height="1.6" rx="0.8" fill="{deep}" fill-opacity="0.8"/>
            </g>
            """#),
        Part(name: "question", casts: true, pivot: CGPoint(x: 12, y: 40), body: #"""
            <defs>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="14" x2="0" y2="38">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M17.5 14.5H29.5C37.2 14.5 40.5 17.8 40.5 25.5V25.5C40.5 33.2 37.2 36.5 29.5 36.5H20.7C18.5 39.5 14.3 41.5 10.3 41.2C9.7 41.1 9.7 40.5 10.2 40.2C12 39.1 12.8 37.4 12.9 35.6C7.68 32.58 6.5 28.66 6.5 25.5V25.5C6.5 17.8 9.8 14.5 17.5 14.5Z"/>
            </clipPath>
            </defs>
            <g transform="rotate(-3 24 26)">
            <path d="M17.5 14.5H29.5C37.2 14.5 40.5 17.8 40.5 25.5V25.5C40.5 33.2 37.2 36.5 29.5 36.5H20.7C18.5 39.5 14.3 41.5 10.3 41.2C9.7 41.1 9.7 40.5 10.2 40.2C12 39.1 12.8 37.4 12.9 35.6C7.68 32.58 6.5 28.66 6.5 25.5V25.5C6.5 17.8 9.8 14.5 17.5 14.5Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M17.5 14.5H29.5C37.2 14.5 40.5 17.8 40.5 25.5V25.5C40.5 33.2 37.2 36.5 29.5 36.5H20.7C18.5 39.5 14.3 41.5 10.3 41.2C9.7 41.1 9.7 40.5 10.2 40.2C12 39.1 12.8 37.4 12.9 35.6C7.68 32.58 6.5 28.66 6.5 25.5V25.5C6.5 17.8 9.8 14.5 17.5 14.5Z" fill="url(#m)"/>
            <g clip-path="url(#f)">
            <path d="M17.5 14.5H29.5C37.2 14.5 40.5 17.8 40.5 25.5V25.5C40.5 33.2 37.2 36.5 29.5 36.5H20.7C18.5 39.5 14.3 41.5 10.3 41.2C9.7 41.1 9.7 40.5 10.2 40.2C12 39.1 12.8 37.4 12.9 35.6C7.68 32.58 6.5 28.66 6.5 25.5V25.5C6.5 17.8 9.8 14.5 17.5 14.5Z" transform="translate(0 .4)" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width=".8"/>
            </g>
            </g>
            """#),
        Part(name: "dot1", casts: false, pivot: CGPoint(x: 16, y: 25.6), body: #"""
            <g transform="rotate(-3 24 26)">
            <circle cx="16" cy="25.6" r="2.25" fill="{onmain}"/>
            </g>
            """#),
        Part(name: "dot2", casts: false, pivot: CGPoint(x: 23.5, y: 25.6), body: #"""
            <g transform="rotate(-3 24 26)">
            <circle cx="23.5" cy="25.6" r="2.25" fill="{onmain}"/>
            </g>
            """#),
        Part(name: "dot3", casts: false, pivot: CGPoint(x: 31, y: 25.6), body: #"""
            <g transform="rotate(-3 24 26)">
            <circle cx="31" cy="25.6" r="2.25" fill="{onmain}"/>
            </g>
            """#),
    ]

    private static let noteParts: [Part] = [
        Part(name: "pad", casts: true, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="w" gradientUnits="userSpaceOnUse" x1="0" y1="6" x2="0" y2="41">
            <stop offset="0" stop-color="#fbfaf7"/>
            <stop offset="1" stop-color="#efebe5"/>
            </linearGradient>
            <linearGradient id="sh" gradientUnits="userSpaceOnUse" x1="0" y1="12.7" x2="0" y2="15.8">
            <stop offset="0" stop-color="#000" stop-opacity="0.2"/>
            <stop offset="1" stop-color="#000" stop-opacity="0"/>
            </linearGradient>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="6" x2="0" y2="13">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M18.94 6H36.06C39.87 6 41.5 7.63 41.5 11.44V35.56C41.5 39.37 39.87 41 36.06 41H18.94C15.13 41 13.5 39.37 13.5 35.56V11.44C13.5 7.63 15.13 6 18.94 6Z"/>
            </clipPath>
            </defs>
            <g transform="rotate(-4 28 24)">
            <path d="M18.94 6H36.06C39.87 6 41.5 7.63 41.5 11.44V35.56C41.5 39.37 39.87 41 36.06 41H18.94C15.13 41 13.5 39.37 13.5 35.56V11.44C13.5 7.63 15.13 6 18.94 6Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <g clip-path="url(#f)">
            <rect x="13" y="5" width="30" height="37" fill="#cfc9c1"/>
            <path d="M18.94 -4H36.06C39.87 -4 41.5 -2.37 41.5 1.44V34.46C41.5 38.27 39.87 39.9 36.06 39.9H18.94C15.13 39.9 13.5 38.27 13.5 34.46V1.44C13.5 -2.37 15.13 -4 18.94 -4Z" fill="#fff"/>
            <path d="M18.94 -4H36.06C39.87 -4 41.5 -2.37 41.5 1.44V33.66C41.5 37.47 39.87 39.1 36.06 39.1H18.94C15.13 39.1 13.5 37.47 13.5 33.66V1.44C13.5 -2.37 15.13 -4 18.94 -4Z" fill="#d8d2ca"/>
            <path d="M18.94 -4H36.06C39.87 -4 41.5 -2.37 41.5 1.44V33.26C41.5 37.07 39.87 38.7 36.06 38.7H18.94C15.13 38.7 13.5 37.07 13.5 33.26V1.44C13.5 -2.37 15.13 -4 18.94 -4Z" fill="url(#w)"/>
            <rect x="13" y="12.7" width="30" height="3.4" fill="url(#sh)"/>
            <rect x="13" y="5" width="30" height="7.8" fill="url(#m)"/>
            <rect x="13" y="12.35" width="30" height=".45" fill="#000" fill-opacity=".16"/>
            <rect x="13" y="6" width="30" height=".7" fill="#fff" fill-opacity=".35"/>
            </g>
            <circle cx="17.4" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M17.4 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M17.15 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="21.45" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M21.45 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M21.2 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="25.5" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M25.5 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M25.25 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="29.55" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M29.55 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M29.3 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="33.6" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M33.6 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M33.35 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="37.65" cy="9.7" r=".82" fill="{deeper}" fill-opacity=".75"/>
            <path d="M37.65 9.6V5.1" fill="none" stroke="#4d4843" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M37.4 9.3V5.2" fill="none" stroke="#f3f1ee" stroke-width="0.4" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M18.94 6H36.06C39.87 6 41.5 7.63 41.5 11.44V35.56C41.5 39.37 39.87 41 36.06 41H18.94C15.13 41 13.5 39.37 13.5 35.56V11.44C13.5 7.63 15.13 6 18.94 6Z" fill="none" stroke="#000" stroke-opacity=".16" stroke-width=".45"/>
            </g>
            """#),
        Part(name: "writing", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <g transform="rotate(-4 28 24)">
            <path d="M17.85 20.83L17.61 20.67L17.59 20.61L17.62 20.53L17.72 20.52L18 20.56L18.21 20.5L17.78 20.15L17.69 19.85L17.77 19.6L17.98 19.35L18.31 19.1L18.58 19L18.89 19.02L19.07 19.22L19.05 19.5L18.96 19.63L18.74 19.76L18.68 19.76L18.6 19.7L18.56 19.6L18.67 19.47L18.73 19.34L18.72 19.3L18.66 19.29L18.47 19.38L18.25 19.55L18.09 19.76L18.06 19.86L18.1 19.97L18.56 20.37L18.62 20.55L18.6 20.66L18.48 20.78L18.33 20.84L18.05 20.86L17.85 20.83ZM19.95 20.71L19.68 20.8L19.54 20.79L19.35 20.73L19.25 20.66L19.17 20.54L19.11 20.37L19.11 20.2L19.19 19.81L19.41 19.43L19.55 19.28L19.7 19.17L19.87 19.11L20.02 19.1L20.25 19.16L20.41 19.3L20.46 19.49L20.39 19.71L20.22 19.92L20.06 20.02L19.84 20.06L19.54 20.03L19.49 20.06L19.46 20.17L19.5 20.36L19.6 20.44L19.79 20.42L20.07 20.24L20.14 20.24L20.21 20.28L20.26 20.37L20.24 20.44L20.11 20.6L19.95 20.71ZM19.9 19.76L20.12 19.55L20.13 19.49L20.07 19.44L19.96 19.42L19.87 19.44L19.61 19.72L19.73 19.77L19.9 19.76ZM21.38 20.71L21.11 20.8L20.97 20.79L20.78 20.73L20.68 20.66L20.6 20.54L20.54 20.37L20.54 20.2L20.62 19.81L20.84 19.43L20.98 19.28L21.13 19.17L21.3 19.11L21.45 19.1L21.67 19.16L21.84 19.3L21.89 19.49L21.82 19.71L21.65 19.92L21.49 20.02L21.27 20.06L20.97 20.03L20.92 20.06L20.89 20.17L20.92 20.36L21.03 20.44L21.22 20.42L21.5 20.24L21.57 20.24L21.64 20.28L21.69 20.37L21.67 20.44L21.54 20.6L21.38 20.71ZM21.32 19.76L21.55 19.55L21.56 19.49L21.5 19.44L21.39 19.42L21.3 19.44L21.04 19.72L21.16 19.77L21.32 19.76ZM23.15 20.88L23.07 20.87L22.97 20.77L22.92 20.35L22.54 20.67L22.36 20.74L22.2 20.74L22.04 20.61L21.94 20.47L21.94 20.19L22.11 19.75L22.38 19.42L22.47 19.37L22.67 19.31L22.86 19.33L23.04 19.4L23.08 19.38L23.3 18.74L23.53 18.2L23.62 18.07L23.73 18.03L23.88 18.11L23.92 18.26L23.62 18.97L23.36 19.77L23.31 20.33L23.33 20.78L23.27 20.85L23.15 20.88ZM22.45 20.36L22.67 20.24L22.88 20.03L22.96 19.82L22.94 19.75L22.86 19.67L22.76 19.65L22.64 19.71L22.42 19.96L22.3 20.34L22.35 20.38L22.45 20.36ZM23.93 20.83L23.69 20.67L23.66 20.61L23.69 20.53L23.79 20.52L24.07 20.56L24.29 20.5L23.85 20.15L23.76 19.85L23.84 19.6L24.05 19.35L24.38 19.1L24.66 19L24.96 19.02L25.14 19.22L25.12 19.5L25.03 19.63L24.81 19.76L24.76 19.76L24.67 19.7L24.63 19.6L24.75 19.47L24.81 19.34L24.8 19.3L24.74 19.29L24.55 19.38L24.32 19.55L24.16 19.76L24.14 19.86L24.18 19.97L24.63 20.37L24.7 20.55L24.67 20.66L24.56 20.78L24.4 20.84L24.13 20.86L23.93 20.83ZM26.43 21.32L26.23 21.22L26.15 21.13L26.13 21.05L26.21 20.41L26.39 19.57L26.5 19.38L26.83 18.56L26.99 18.33L27.28 18.03L27.54 17.94L27.74 17.95L27.96 18.11L28 18.19L27.99 18.29L27.71 18.73L27.59 18.76L27.53 18.71L27.54 18.57L27.63 18.34L27.59 18.28L27.51 18.28L27.3 18.48L27.13 18.76L26.87 19.34L26.98 19.35L27.27 19.29L27.36 19.31L27.42 19.41L27.45 19.57L27.26 19.65L26.79 19.75L26.72 19.8L26.55 20.53L26.47 21.21L26.43 21.32ZM27.81 20.77L27.64 20.69L27.48 20.41L27.47 20.21L27.51 20.17L27.58 19.88L27.82 19.52L28.09 19.29L28.32 19.18L28.61 19.18L28.8 19.31L28.87 19.48L28.86 19.76L28.78 20.05L28.59 20.35L28.38 20.56L28.11 20.72L27.81 20.77ZM28.25 20.25L28.36 20.12L28.48 19.8L28.49 19.61L28.43 19.55L28.29 19.61L28.05 19.86L27.96 20.01L27.9 20.2L27.91 20.33L27.97 20.39L28.09 20.37L28.25 20.25ZM29.15 20.68L29.03 20.55L29.06 20.31L29.23 19.68L29.46 19.14L29.64 19.1L29.72 19.13L29.75 19.18L29.74 19.32L29.53 19.79L29.74 19.59L30.06 19.38L30.32 19.3L30.5 19.35L30.59 19.47L30.54 19.56L30.21 19.68L29.78 19.94L29.51 20.23L29.41 20.57L29.34 20.68L29.24 20.74L29.15 20.68ZM34.1 21.01L33.99 21.01L33.92 20.95L33.88 20.82L33.88 20.6L34.36 18.58L33.63 19.91L33.34 20.32L33.09 20.56L32.89 20.69L32.74 20.71L32.62 20.64L32.51 20.41L32.54 19.96L32.8 18.94L32.8 18.83L31.98 20.37L31.6 21.01L31.57 21.05L31.49 21.01L31.39 20.86L31.38 20.69L31.46 20.48L32.77 18.17L32.91 18L33 18.01L33.13 18.1L33.22 18.24L33.24 18.35L33.17 18.89L32.92 20.04L32.93 20.21L33 20.16L33.33 19.67L34.03 18.48L34.38 17.95L34.45 17.9L34.59 17.91L34.72 18.01L34.78 18.1L34.81 18.22L34.78 18.43L34.38 20.03L34.31 20.42L34.29 20.76L34.23 20.92L34.1 21.01ZM34.86 20.71L34.73 20.6L34.67 20.47L34.71 20.3L34.9 19.89L35.07 19.63L35.24 19.42L35.46 19.21L35.63 19.11L35.82 19.12L36.31 19.53L36.21 19.82L36.21 20.04L36.31 20.3L36.53 20.42L36.53 20.55L36.48 20.63L36.42 20.66L36.28 20.66L36.09 20.6L35.97 20.48L35.84 20.2L35.46 20.57L35.22 20.71L35.03 20.76L34.86 20.71ZM35.1 20.36L35.31 20.24L35.7 19.9L35.88 19.63L35.8 19.5L35.74 19.47L35.68 19.49L35.52 19.63L35.21 20.09L35.1 20.36ZM36.61 21.69L36.39 21.71L36.13 21.65L35.97 21.54L35.96 21.38L36.04 21.32L36.14 21.3L36.35 21.4L36.49 21.4L36.63 21.34L36.74 21.23L37.17 20.52L37.73 19.27L37.84 19.2L37.94 19.22L38.05 19.38L38.03 19.52L37.42 20.84L37.04 21.41L36.79 21.6L36.61 21.69ZM37.14 20.72L37.04 20.67L36.91 20.52L36.85 20.4L36.79 20.15L36.78 19.74L36.81 19.22L36.88 19.11L36.96 19.09L37.07 19.13L37.14 19.26L37.17 19.49L37.16 20.1L37.2 20.28L37.31 20.43L37.26 20.61L37.14 20.72ZM18.15 25.42L17.9 25.4L17.7 25.26L17.62 25.09L17.64 24.72L17.79 24.27L17.97 24.01L18.22 23.77L18.52 23.7L18.71 23.77L18.84 23.93L18.89 24.1L18.85 24.27L18.75 24.42L18.65 24.47L18.57 24.47L18.48 24.41L18.52 24.08L18.45 24.06L18.32 24.13L18.21 24.25L18.12 24.43L18 24.82L17.99 24.98L18.06 25.04L18.25 25.02L18.52 24.84L18.67 24.69L18.81 24.69L18.93 24.82L18.81 25L18.62 25.18L18.36 25.34L18.15 25.42ZM19.29 25.31L19.16 25.2L19.09 25.07L19.13 24.9L19.32 24.49L19.49 24.23L19.66 24.02L19.89 23.81L20.06 23.71L20.24 23.72L20.73 24.13L20.64 24.42L20.63 24.64L20.74 24.9L20.95 25.02L20.95 25.15L20.91 25.23L20.84 25.26L20.71 25.26L20.51 25.2L20.4 25.08L20.27 24.8L19.89 25.17L19.65 25.31L19.45 25.36L19.29 25.31ZM19.52 24.96L19.74 24.84L20.12 24.5L20.31 24.23L20.23 24.1L20.16 24.07L20.1 24.09L19.95 24.23L19.64 24.69L19.52 24.96ZM21.27 25.45L21.2 25.45L21.13 25.4L21.04 25.21L21.03 25L21.11 24.69L21.83 22.66L21.87 22.61L22.03 22.57L22.19 22.75L22.18 22.91L21.63 24.21L21.4 24.99L21.35 25.34L21.27 25.45ZM22.03 25.45L21.96 25.45L21.89 25.4L21.8 25.21L21.79 25L21.87 24.69L22.59 22.66L22.64 22.61L22.79 22.57L22.95 22.75L22.94 22.91L22.39 24.21L22.16 24.99L22.11 25.34L22.03 25.45ZM23.48 25.54L23.41 25.47L23.41 25.38L23.78 24.63L23.85 24.3L24.1 24.08L24.82 22.81L25.02 22.54L25.15 22.44L25.28 22.45L25.46 22.54L25.6 22.68L25.66 22.84L25.49 24.79L25.48 25.46L25.41 25.49L25.24 25.47L25.14 25.43L25.1 25.38L25.13 24.36L24.83 24.38L24.35 24.46L24.25 24.53L24 24.93L23.81 25.4L23.63 25.66ZM24.51 24.07L25.04 23.98L25.17 24.02L25.3 23.13L25.29 22.84L25.08 23.11L24.81 23.58L24.61 23.84L24.51 24.07ZM27.3 25.3L27.15 25.26L27.05 25.13L27.05 24.63L27.01 24.55L26.85 24.61L26.58 24.79L26.29 25.03L26.09 25.26L25.99 25.25L25.84 25.11L25.79 25.04L25.81 24.86L26.11 24.14L26.2 23.84L26.3 23.82L26.44 23.86L26.51 23.91L26.55 24.01L26.52 24.22L26.33 24.6L26.86 24.2L27.09 24.06L27.23 24.08L27.39 24.19L27.41 24.23L27.38 24.85L27.48 25.12L27.42 25.23L27.3 25.3ZM29.27 25.3L29.11 25.26L29.01 25.13L29.02 24.63L28.97 24.55L28.81 24.61L28.55 24.79L28.26 25.03L28.05 25.26L27.95 25.25L27.8 25.11L27.75 25.04L27.78 24.86L28.08 24.14L28.17 23.84L28.27 23.82L28.41 23.86L28.47 23.91L28.51 24.01L28.48 24.22L28.29 24.6L28.82 24.2L29.06 24.06L29.19 24.08L29.35 24.19L29.37 24.23L29.35 24.85L29.44 25.12L29.38 25.23L29.27 25.3ZM29.87 25.31L29.74 25.2L29.67 25.07L29.71 24.9L29.9 24.49L30.07 24.23L30.24 24.02L30.46 23.81L30.63 23.71L30.82 23.72L31.31 24.13L31.22 24.42L31.21 24.64L31.32 24.9L31.53 25.02L31.53 25.15L31.48 25.23L31.42 25.26L31.29 25.26L31.09 25.2L30.98 25.08L30.85 24.8L30.47 25.17L30.23 25.31L30.03 25.36L29.87 25.31ZM30.1 24.96L30.32 24.84L30.7 24.5L30.89 24.23L30.81 24.1L30.74 24.07L30.68 24.09L30.53 24.23L30.22 24.69L30.1 24.96ZM17.46 31L17.37 30.98L17.29 30.8L17.41 30.09L17.46 30.03L17.6 29.5L18.03 28.24L18.12 28.16L18.22 28.16L18.3 28.2L18.36 28.33L18.34 28.5L18.25 28.67L18.51 28.56L18.79 28.57L18.9 28.63L19.01 28.76L19.06 28.93L19.06 29.05L18.92 29.35L18.7 29.58L18.21 29.8L18.06 29.82L17.92 29.8L17.85 30L17.77 30.09L17.78 30.19L17.63 30.83L17.55 30.95L17.46 31ZM18.01 29.5L18.32 29.39L18.53 29.25L18.67 29.06L18.67 28.96L18.62 28.88L18.56 28.85L18.45 28.87L18.18 29.07L18.01 29.34L17.98 29.45L18.01 29.5ZM19.35 29.91L19.22 29.8L19.15 29.67L19.19 29.5L19.38 29.09L19.55 28.83L19.72 28.62L19.95 28.41L20.11 28.31L20.3 28.32L20.79 28.73L20.7 29.02L20.69 29.24L20.8 29.5L21.01 29.62L21.01 29.75L20.97 29.83L20.9 29.86L20.77 29.86L20.57 29.8L20.46 29.68L20.33 29.4L19.95 29.77L19.71 29.91L19.51 29.96L19.35 29.91ZM19.58 29.56L19.8 29.44L20.18 29.1L20.37 28.83L20.29 28.7L20.22 28.67L20.16 28.69L20.01 28.83L19.7 29.29L19.58 29.56ZM21.17 29.93L21.1 29.72L21.15 29.44L21.42 28.64L21.54 28.61L21.74 28.79L21.75 28.9L21.42 29.91L21.29 29.99L21.17 29.93ZM21.63 28.21L21.56 28.13L21.53 28.01L21.66 27.76L21.77 27.65L21.93 27.69L22.03 27.82L22.04 27.94L22.01 28.03L21.91 28.16L21.83 28.22L21.7 28.24L21.63 28.21ZM23.46 29.9L23.3 29.86L23.2 29.73L23.21 29.23L23.16 29.15L23 29.21L22.74 29.39L22.45 29.63L22.24 29.86L22.15 29.85L21.99 29.71L21.94 29.64L21.97 29.46L22.27 28.74L22.36 28.44L22.46 28.42L22.6 28.46L22.66 28.51L22.7 28.61L22.67 28.82L22.48 29.2L23.01 28.8L23.25 28.66L23.38 28.68L23.54 28.79L23.56 28.83L23.54 29.45L23.63 29.72L23.57 29.83L23.46 29.9ZM24.26 30L24.1 29.89L23.96 29.66L24 29.16L24.25 28.52L24.05 28.46L24.01 28.37L24.09 28.23L24.39 28.2L24.7 27.69L24.78 27.63L24.94 27.61L25.01 27.65L25.05 27.75L24.81 28.18L25.21 28.18L25.3 28.29L25.3 28.43L25.22 28.46L24.72 28.5L24.64 28.53L24.47 28.83L24.29 29.57L24.32 29.64L24.37 29.66L24.63 29.66L25.03 29.46L25.13 29.59L25.11 29.71L25.01 29.82L24.75 29.95L24.47 30.01L24.26 30ZM27.58 30.08L27.5 30.07L27.39 29.97L27.35 29.55L26.96 29.87L26.78 29.94L26.62 29.94L26.47 29.81L26.36 29.67L26.37 29.39L26.53 28.95L26.8 28.62L26.9 28.57L27.1 28.51L27.28 28.53L27.46 28.6L27.51 28.58L27.72 27.94L27.95 27.4L28.04 27.27L28.15 27.23L28.3 27.31L28.35 27.46L28.04 28.17L27.78 28.97L27.73 29.53L27.75 29.98L27.69 30.05L27.58 30.08ZM26.87 29.56L27.09 29.44L27.3 29.23L27.38 29.02L27.36 28.95L27.28 28.87L27.18 28.85L27.06 28.91L26.84 29.16L26.72 29.54L26.77 29.58L26.87 29.56ZM28.42 29.97L28.25 29.89L28.09 29.61L28.08 29.41L28.11 29.37L28.18 29.08L28.43 28.72L28.7 28.49L28.93 28.38L29.22 28.38L29.4 28.51L29.47 28.68L29.47 28.96L29.38 29.25L29.19 29.55L28.98 29.76L28.72 29.92L28.42 29.97ZM28.85 29.45L28.96 29.32L29.09 29L29.1 28.81L29.03 28.75L28.9 28.81L28.66 29.06L28.57 29.21L28.51 29.4L28.52 29.53L28.58 29.59L28.69 29.57L28.85 29.45ZM29.97 29.97L29.8 29.89L29.63 29.61L29.63 29.41L29.66 29.37L29.73 29.08L29.98 28.72L30.25 28.49L30.48 28.38L30.76 28.38L30.95 28.51L31.02 28.68L31.02 28.96L30.93 29.25L30.74 29.55L30.53 29.76L30.27 29.92L29.97 29.97ZM30.4 29.45L30.51 29.32L30.64 29L30.65 28.81L30.58 28.75L30.44 28.81L30.21 29.06L30.11 29.21L30.06 29.4L30.06 29.53L30.13 29.59L30.24 29.57L30.4 29.45ZM31.3 29.88L31.19 29.75L31.21 29.51L31.38 28.88L31.61 28.34L31.79 28.3L31.88 28.33L31.91 28.38L31.89 28.52L31.69 28.99L31.9 28.79L32.21 28.58L32.48 28.5L32.66 28.55L32.75 28.67L32.69 28.76L32.37 28.88L31.94 29.14L31.66 29.43L31.57 29.77L31.5 29.88L31.4 29.94L31.3 29.88ZM19.1 34.5L18.94 34.46L18.84 34.33L18.84 33.83L18.8 33.75L18.64 33.81L18.37 33.99L18.09 34.23L17.88 34.46L17.78 34.45L17.63 34.31L17.58 34.24L17.61 34.06L17.9 33.34L17.99 33.04L18.09 33.02L18.23 33.06L18.3 33.11L18.34 33.21L18.31 33.42L18.12 33.8L18.65 33.4L18.88 33.26L19.02 33.28L19.18 33.39L19.2 33.43L19.17 34.05L19.27 34.32L19.21 34.43L19.1 34.5ZM20.42 34.51L20.15 34.6L20.01 34.59L19.82 34.53L19.72 34.46L19.64 34.34L19.58 34.17L19.57 34L19.66 33.61L19.87 33.23L20.01 33.08L20.17 32.97L20.34 32.91L20.49 32.9L20.71 32.96L20.88 33.1L20.93 33.29L20.85 33.51L20.69 33.72L20.53 33.82L20.3 33.86L20 33.83L19.95 33.86L19.93 33.97L19.96 34.16L20.07 34.24L20.26 34.22L20.54 34.04L20.61 34.04L20.67 34.08L20.73 34.17L20.71 34.24L20.57 34.4L20.42 34.51ZM20.36 33.56L20.59 33.35L20.6 33.29L20.54 33.24L20.43 33.22L20.34 33.24L20.07 33.52L20.2 33.57L20.36 33.56ZM21.32 34.47L21.26 34.45L21.16 34.32L21.09 34.14L21.06 33.93L21.08 33.64L21.16 33.25L21.22 33.09L21.28 33.01L21.38 32.98L21.46 33L21.55 33.15L21.44 33.94L21.46 34.01L21.57 33.93L21.74 33.7L21.86 33.49L21.99 33.15L22.08 33.06L22.15 33.05L22.28 33.1L22.34 33.24L22.34 33.33L22.17 33.82L22.17 34.01L22.21 34.05L22.34 34.02L22.52 33.84L22.9 33.24L23 33.2L23.11 33.26L23.14 33.45L23.02 33.8L22.77 34.1L22.53 34.32L22.31 34.42L22.07 34.42L21.94 34.31L21.88 34.08L21.81 34.11L21.69 34.26L21.56 34.37L21.32 34.47ZM24.49 34.63L24.25 34.47L24.23 34.41L24.26 34.33L24.35 34.32L24.64 34.36L24.85 34.3L24.41 33.95L24.33 33.65L24.41 33.4L24.62 33.15L24.95 32.9L25.22 32.8L25.52 32.82L25.7 33.02L25.69 33.3L25.6 33.43L25.38 33.56L25.32 33.56L25.24 33.5L25.2 33.4L25.31 33.27L25.37 33.14L25.36 33.1L25.3 33.09L25.11 33.18L24.89 33.35L24.73 33.56L24.7 33.66L24.74 33.77L25.2 34.17L25.26 34.35L25.24 34.46L25.12 34.58L24.97 34.64L24.69 34.66L24.49 34.63ZM26.06 34.57L25.89 34.49L25.72 34.21L25.72 34.01L25.75 33.97L25.82 33.68L26.07 33.32L26.34 33.09L26.57 32.98L26.85 32.98L27.04 33.11L27.11 33.28L27.11 33.56L27.02 33.85L26.83 34.15L26.62 34.36L26.36 34.52L26.06 34.57ZM26.49 34.05L26.6 33.92L26.73 33.6L26.74 33.41L26.67 33.35L26.53 33.41L26.3 33.66L26.2 33.81L26.15 34L26.15 34.13L26.22 34.19L26.33 34.17L26.49 34.05ZM28.78 34.5L28.62 34.46L28.52 34.33L28.53 33.83L28.48 33.75L28.32 33.81L28.06 33.99L27.77 34.23L27.56 34.46L27.47 34.45L27.32 34.31L27.27 34.24L27.29 34.06L27.59 33.34L27.68 33.04L27.78 33.02L27.92 33.06L27.98 33.11L28.02 33.21L27.99 33.42L27.81 33.8L28.33 33.4L28.57 33.26L28.71 33.28L28.86 33.39L28.88 33.43L28.86 34.05L28.96 34.32L28.89 34.43L28.78 34.5ZM29.76 35.46L29.58 35.46L29.39 35.36L29.24 35.15L29.12 34.82L29.2 34.76L29.37 34.78L29.53 35.04L29.61 35.09L29.67 35.08L29.78 34.95L30.04 34.15L30.12 34.06L29.75 34.31L29.47 34.3L29.36 34.21L29.29 34.1L29.25 34L29.26 33.83L29.33 33.53L29.58 33.19L29.85 32.97L30.14 32.9L30.26 32.93L30.41 33.04L30.61 33.26L30.67 33.43L30.64 33.54L30.47 33.82L30.1 35.03L29.98 35.24L29.76 35.46ZM29.67 33.98L29.91 33.92L30.1 33.68L30.19 33.45L30.19 33.32L30.15 33.26L30.06 33.25L29.95 33.29L29.74 33.52L29.63 33.8L29.63 33.92L29.67 33.98Z" fill="#2c2926" stroke="#2c2926" stroke-width=".12"/>
            </g>
            """#),
        Part(name: "pencil", casts: true, pivot: CGPoint(x: 33.9, y: 40.6), body: #"""
            <defs>
            <linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="-2.2" x2="0" y2="2.2">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.34" stop-color="{hi}"/>
            <stop offset="0.35" stop-color="{main}"/>
            <stop offset="0.68" stop-color="{main}"/>
            <stop offset="0.69" stop-color="{lo}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <linearGradient id="v" gradientUnits="userSpaceOnUse" x1="0" y1="-2.2" x2="0" y2="2.2">
            <stop offset="0" stop-color="#f7f6f4"/>
            <stop offset="0.35" stop-color="#d3d0cb"/>
            <stop offset="0.72" stop-color="#a29e98"/>
            <stop offset="1" stop-color="#c4c0ba"/>
            </linearGradient>
            <linearGradient id="wd" gradientUnits="userSpaceOnUse" x1="0" y1="-2.2" x2="0" y2="2.2">
            <stop offset="0" stop-color="#fbe6c6"/>
            <stop offset="0.5" stop-color="#f1d2a4"/>
            <stop offset="1" stop-color="#dcb582"/>
            </linearGradient>
            </defs>
            <g transform="translate(50.5 18.6) rotate(127)">
            <path d="M0 -2.2H21.4L27.2 -.35Q27.9 0 27.2 .35L21.4 2.2H0Q-2.2 2.2 -2.2 0Q-2.2 -2.2 0 -2.2Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M21.4 -2.2L27.2 -.35Q27.9 0 27.2 .35L21.4 2.2Q20.6 1.5 21.2 .75Q20.4 0 21.2 -.75Q20.6 -1.5 21.4 -2.2Z" fill="url(#wd)"/>
            <path d="M25.4 -.95L27.2 -.35Q27.9 0 27.2 .35L25.4 .95Q25.7 0 25.4 -.95Z" fill="#2c2926"/>
            <path d="M3.4 -2.2H21.4Q20.6 -1.5 21.2 -.75Q20.4 0 21.2 .75Q20.6 1.5 21.4 2.2H3.4Z" fill="url(#g)"/>
            <rect x=".9" y="-2.2" width="2.7" height="4.4" fill="url(#v)"/>
            <path d="M1.7 -2.2V2.2M2.6 -2.2V2.2" stroke="#000" stroke-opacity=".22" stroke-width=".3"/>
            <path d="M.9 -2.2H0Q-2.2 -2.2 -2.2 0Q-2.2 2.2 0 2.2H.9Z" fill="#ef9a94"/>
            <path d="M.9 -1.9H0Q-1.6 -1.8 -1.9 -.5" fill="none" stroke="#fff" stroke-width="0.5" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.5"/>
            </g>
            """#),
    ]

    private static let repeatParts: [Part] = [
        Part(name: "edge", casts: true, pivot: CGPoint(x: 30, y: 24), body: #"""
            <path d="M14.8 27A15.2 15.2 0 1 1 45.2 27A15.2 15.2 0 1 1 14.8 27Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M20.6 38.6L17.6 43.2M39.4 38.6L42.4 43.2" fill="none" stroke="#fffefb" stroke-width="5.1" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M30 12V7.4" fill="none" stroke="#fffefb" stroke-width="4.3" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M28 6.8A2 2 0 1 1 32 6.8A2 2 0 1 1 28 6.8Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <g transform="translate(18.7 14.4) rotate(-41)">
            <path d="M-5.6 0A5.6 5.4 0 0 1 5.6 0Q5.6 .9 4.7 .9H-4.7Q-5.6 .9 -5.6 0Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            </g>
            <g transform="translate(41.3 14.4) rotate(41)">
            <path d="M-5.6 0A5.6 5.4 0 0 1 5.6 0Q5.6 .9 4.7 .9H-4.7Q-5.6 .9 -5.6 0Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            </g>
            <path d="M20.6 38.6L17.6 43.2M39.4 38.6L42.4 43.2" fill="none" stroke="#57524c" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M20.6 38.6L17.6 43.2M39.4 38.6L42.4 43.2" fill="none" stroke="#8f8a83" stroke-width="0.7" stroke-linecap="round" stroke-linejoin="round"/>
            """#),
        Part(name: "hammer", casts: false, pivot: CGPoint(x: 30, y: 14), body: #"""
            <defs>
            <linearGradient id="s" gradientUnits="userSpaceOnUse" x1="28.5" y1="5" x2="31.5" y2="8.8">
            <stop offset="0" stop-color="#f7f6f4"/>
            <stop offset="0.35" stop-color="#d3d0cb"/>
            <stop offset="0.72" stop-color="#a29e98"/>
            <stop offset="1" stop-color="#c4c0ba"/>
            </linearGradient>
            </defs>
            <path d="M30 12V7.4" fill="none" stroke="#8b8680" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="30" cy="6.8" r="2" fill="url(#s)"/>
            """#),
        Part(name: "bell1", casts: false, pivot: CGPoint(x: 22, y: 19), body: #"""
            <defs>
            <linearGradient id="s" gradientUnits="userSpaceOnUse" x1="-5" y1="-4" x2="5" y2="1">
            <stop offset="0" stop-color="#f7f6f4"/>
            <stop offset="0.35" stop-color="#d3d0cb"/>
            <stop offset="0.72" stop-color="#a29e98"/>
            <stop offset="1" stop-color="#c4c0ba"/>
            </linearGradient>
            </defs>
            <g transform="translate(18.7 14.4) rotate(-41)">
            <path d="M-5.6 0A5.6 5.4 0 0 1 5.6 0Q5.6 .9 4.7 .9H-4.7Q-5.6 .9 -5.6 0Z" fill="url(#s)"/>
            <path d="M-3.7 -1.6Q-2.8 -3.7 -.6 -4" fill="none" stroke="#fff" stroke-width="0.8" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.8"/>
            <path d="M-5 .5H5" fill="none" stroke="#77726b" stroke-width="0.5" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.6"/>
            </g>
            """#),
        Part(name: "bell2", casts: false, pivot: CGPoint(x: 38, y: 19), body: #"""
            <defs>
            <linearGradient id="s" gradientUnits="userSpaceOnUse" x1="-5" y1="-4" x2="5" y2="1">
            <stop offset="0" stop-color="#f7f6f4"/>
            <stop offset="0.35" stop-color="#d3d0cb"/>
            <stop offset="0.72" stop-color="#a29e98"/>
            <stop offset="1" stop-color="#c4c0ba"/>
            </linearGradient>
            </defs>
            <g transform="translate(41.3 14.4) rotate(41)">
            <path d="M-5.6 0A5.6 5.4 0 0 1 5.6 0Q5.6 .9 4.7 .9H-4.7Q-5.6 .9 -5.6 0Z" fill="url(#s)"/>
            <path d="M-3.7 -1.6Q-2.8 -3.7 -.6 -4" fill="none" stroke="#fff" stroke-width="0.8" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.8"/>
            <path d="M-5 .5H5" fill="none" stroke="#77726b" stroke-width="0.5" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.6"/>
            </g>
            """#),
        Part(name: "case", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="12" x2="0" y2="42">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M14.8 27A15.2 15.2 0 1 1 45.2 27A15.2 15.2 0 1 1 14.8 27Z"/>
            </clipPath>
            <linearGradient id="w" gradientUnits="userSpaceOnUse" x1="0" y1="16" x2="0" y2="38">
            <stop offset="0" stop-color="#f6f4f1"/>
            <stop offset="1" stop-color="#fffefc"/>
            </linearGradient>
            </defs>
            <path d="M14.8 27A15.2 15.2 0 1 1 45.2 27A15.2 15.2 0 1 1 14.8 27Z" fill="url(#m)"/>
            <g clip-path="url(#f)">
            <path d="M14.8 27A15.2 15.2 0 1 1 45.2 27A15.2 15.2 0 1 1 14.8 27Z" transform="translate(0 .4)" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width=".8"/>
            </g>
            <path d="M18.3 27A11.7 11.7 0 1 1 41.7 27A11.7 11.7 0 1 1 18.3 27Z" fill="{lo}"/>
            <path d="M18.7 27A11.3 11.3 0 1 1 41.3 27A11.3 11.3 0 1 1 18.7 27Z" fill="url(#w)"/>
            <path d="M18.7 27A11.3 11.3 0 0 1 41.3 27A11.3 10.4 0 0 0 18.7 27Z" fill="#000" fill-opacity=".1"/>
            """#),
        Part(name: "arrow", casts: false, pivot: CGPoint(x: 30, y: 27), body: #"""
            <g transform="translate(60 0) scale(-1 1)">
            <path d="M35.75 22.51A7.3 7.3 0 1 1 25.12 21.58" fill="none" stroke="{deep}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M32.97 20.33L33.77 24.36L38.19 21.26Z" fill="{deep}" stroke="{deep}" stroke-width=".7" stroke-linejoin="round"/>
            </g>
            """#),
        Part(name: "hands", casts: false, pivot: CGPoint(x: 30, y: 27), body: #"""
            <path d="M30 23.1V27L32.6 28.5" fill="none" stroke="#2c2926" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/>
            """#),
    ]

    private static let taskParts: [Part] = [
        Part(name: "key", casts: true, pivot: CGPoint(x: 42, y: 34.3), body: #"""
            <defs>
            <linearGradient id="s" gradientUnits="userSpaceOnUse" x1="46" y1="30" x2="49" y2="39">
            <stop offset="0" stop-color="#f7f6f4"/>
            <stop offset="0.35" stop-color="#d3d0cb"/>
            <stop offset="0.72" stop-color="#a29e98"/>
            <stop offset="1" stop-color="#c4c0ba"/>
            </linearGradient>
            </defs>
            <path d="M45 33.4C46 29.6 51.4 29.4 51.4 32.6C51.4 34 49.8 34.2 49.8 34.2C49.8 34.2 51.4 34.6 51.4 36C51.4 39.2 46 38.8 45 35.2Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M39.6 34.3H45.6" fill="none" stroke="#fffefb" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M39.6 34.3H45.6" fill="none" stroke="#8b8680" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M45 33.4C46 29.6 51.4 29.4 51.4 32.6C51.4 34 49.8 34.2 49.8 34.2C49.8 34.2 51.4 34.6 51.4 36C51.4 39.2 46 38.8 45 35.2Z" fill="url(#s)"/>
            <circle cx="48.6" cy="32.4" r=".95" fill="#6d6862"/>
            <circle cx="48.6" cy="36.2" r=".95" fill="#6d6862"/>
            <path d="M46.1 32.6C46.9 30.9 49 30.3 50.2 31" fill="none" stroke="#fff" stroke-width="0.6" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.8"/>
            """#),
        Part(name: "arm", casts: true, pivot: CGPoint(x: 20.6, y: 31), body: #"""
            <path d="M20.6 31L15.8 33.2L13.4 28.6" fill="none" stroke="#fffefb" stroke-width="4.9" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M11.3 27.9A1.9 1.9 0 1 1 15.1 27.9A1.9 1.9 0 1 1 11.3 27.9Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M20.6 31L15.8 33.2L13.4 28.6" fill="none" stroke="#8b8680" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M20.6 31L15.8 33.2L13.4 28.6" fill="none" stroke="#d6d3ce" stroke-width="0.7" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="13.2" cy="27.9" r="1.9" fill="{main}"/>
            """#),
        Part(name: "edge", casts: true, pivot: CGPoint(x: 30, y: 24), body: #"""
            <path d="M24.12 8.2H35.88C41.22 8.2 43.5 10.48 43.5 15.82V18.18C43.5 23.52 41.22 25.8 35.88 25.8H24.12C18.78 25.8 16.5 23.52 16.5 18.18V15.82C16.5 10.48 18.78 8.2 24.12 8.2Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M25.44 26.6H34.56C38.37 26.6 40 28.23 40 32.04V34.56C40 38.37 38.37 40 34.56 40H25.44C21.63 40 20 38.37 20 34.56V32.04C20 28.23 21.63 26.6 25.44 26.6Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M22.5 41.4H25.7C26.89 41.4 27.4 41.91 27.4 43.1V43.1C27.4 44.29 26.89 44.8 25.7 44.8H22.5C21.31 44.8 20.8 44.29 20.8 43.1V43.1C20.8 41.91 21.31 41.4 22.5 41.4Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M34.3 41.4H37.5C38.69 41.4 39.2 41.91 39.2 43.1V43.1C39.2 44.29 38.69 44.8 37.5 44.8H34.3C33.11 44.8 32.6 44.29 32.6 43.1V43.1C32.6 41.91 33.11 41.4 34.3 41.4Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M30 8.6V5.2" fill="none" stroke="#fffefb" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M28.1 4.4A1.9 1.9 0 1 1 31.9 4.4A1.9 1.9 0 1 1 28.1 4.4Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M25 39V42.4M35 39V42.4" fill="none" stroke="#fffefb" stroke-width="4.9" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M25 39V42.4M35 39V42.4" fill="none" stroke="#8b8680" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M22.5 41.4H25.7C26.89 41.4 27.4 41.91 27.4 43.1V43.1C27.4 44.29 26.89 44.8 25.7 44.8H22.5C21.31 44.8 20.8 44.29 20.8 43.1V43.1C20.8 41.91 21.31 41.4 22.5 41.4Z" fill="#4a453f"/>
            <path d="M34.3 41.4H37.5C38.69 41.4 39.2 41.91 39.2 43.1V43.1C39.2 44.29 38.69 44.8 37.5 44.8H34.3C33.11 44.8 32.6 44.29 32.6 43.1V43.1C32.6 41.91 33.11 41.4 34.3 41.4Z" fill="#4a453f"/>
            """#),
        Part(name: "body", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="p" gradientUnits="userSpaceOnUse" x1="0" y1="26" x2="0" y2="40">
            <stop offset="0" stop-color="{pale}"/>
            <stop offset="1" stop-color="{pale2}"/>
            </linearGradient>
            <clipPath id="b">
            <path d="M25.44 26.6H34.56C38.37 26.6 40 28.23 40 32.04V34.56C40 38.37 38.37 40 34.56 40H25.44C21.63 40 20 38.37 20 34.56V32.04C20 28.23 21.63 26.6 25.44 26.6Z"/>
            </clipPath>
            </defs>
            <path d="M25.44 26.6H34.56C38.37 26.6 40 28.23 40 32.04V34.56C40 38.37 38.37 40 34.56 40H25.44C21.63 40 20 38.37 20 34.56V32.04C20 28.23 21.63 26.6 25.44 26.6Z" fill="url(#p)"/>
            <g clip-path="url(#b)">
            <path d="M19 26.6H41" stroke="#000" stroke-opacity=".12" stroke-width="2.6"/>
            </g>
            <path d="M25.44 26.6H34.56C38.37 26.6 40 28.23 40 32.04V34.56C40 38.37 38.37 40 34.56 40H25.44C21.63 40 20 38.37 20 34.56V32.04C20 28.23 21.63 26.6 25.44 26.6Z" fill="none" stroke="#000" stroke-opacity=".08" stroke-width=".4"/>
            """#),
        Part(name: "tick", casts: false, pivot: CGPoint(x: 30, y: 34), body: #"""
            <path d="M26.3 34.4L28.9 37L34.1 31.2" fill="none" stroke="{deep}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
            """#),
        Part(name: "head", casts: false, pivot: CGPoint(x: 30, y: 26), body: #"""
            <defs>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="8" x2="0" y2="26">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M24.12 8.2H35.88C41.22 8.2 43.5 10.48 43.5 15.82V18.18C43.5 23.52 41.22 25.8 35.88 25.8H24.12C18.78 25.8 16.5 23.52 16.5 18.18V15.82C16.5 10.48 18.78 8.2 24.12 8.2Z"/>
            </clipPath>
            <clipPath id="k">
            <path d="M24.97 11.4H35.03C38.65 11.4 40.2 12.95 40.2 16.57V17.43C40.2 21.05 38.65 22.6 35.03 22.6H24.97C21.35 22.6 19.8 21.05 19.8 17.43V16.57C19.8 12.95 21.35 11.4 24.97 11.4Z"/>
            </clipPath>
            <linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="11" x2="0" y2="23">
            <stop offset="0" stop-color="#3b3733"/>
            <stop offset="1" stop-color="#25221f"/>
            </linearGradient>
            </defs>
            <path d="M30 8.6V5.2" fill="none" stroke="#8b8680" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
            <circle cx="30" cy="4.4" r="1.9" fill="{main}"/>
            <circle cx="29.4" cy="3.8" r=".55" fill="#fff" fill-opacity=".6"/>
            <path d="M24.12 8.2H35.88C41.22 8.2 43.5 10.48 43.5 15.82V18.18C43.5 23.52 41.22 25.8 35.88 25.8H24.12C18.78 25.8 16.5 23.52 16.5 18.18V15.82C16.5 10.48 18.78 8.2 24.12 8.2Z" fill="url(#m)"/>
            <g clip-path="url(#f)">
            <path d="M24.12 8.2H35.88C41.22 8.2 43.5 10.48 43.5 15.82V18.18C43.5 23.52 41.22 25.8 35.88 25.8H24.12C18.78 25.8 16.5 23.52 16.5 18.18V15.82C16.5 10.48 18.78 8.2 24.12 8.2Z" transform="translate(0 .4)" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width=".8"/>
            </g>
            <path d="M24.97 11.4H35.03C38.65 11.4 40.2 12.95 40.2 16.57V17.43C40.2 21.05 38.65 22.6 35.03 22.6H24.97C21.35 22.6 19.8 21.05 19.8 17.43V16.57C19.8 12.95 21.35 11.4 24.97 11.4Z" transform="translate(0 .45)" fill="#fff" fill-opacity=".3"/>
            <path d="M24.97 11.4H35.03C38.65 11.4 40.2 12.95 40.2 16.57V17.43C40.2 21.05 38.65 22.6 35.03 22.6H24.97C21.35 22.6 19.8 21.05 19.8 17.43V16.57C19.8 12.95 21.35 11.4 24.97 11.4Z" fill="url(#g)"/>
            <g clip-path="url(#k)">
            <path d="M18 11H28L22 24H18Z" fill="#fff" fill-opacity=".07"/>
            </g>
            """#),
        Part(name: "eyes", casts: false, pivot: CGPoint(x: 30, y: 26), body: #"""
            <rect x="24.7" y="14" width="2.5" height="4" rx="2" fill="#fff"/>
            <rect x="32.8" y="14" width="2.5" height="4" rx="2" fill="#fff"/>
            <path d="M28.3 19Q30 20.5 31.7 19" fill="none" stroke="#fff" stroke-width="1" stroke-linecap="round" stroke-linejoin="round"/>
            """#),
    ]

    private static let easelParts: [Part] = [
        Part(name: "edge", casts: true, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="d" gradientUnits="userSpaceOnUse" x1="14" y1="4" x2="46" y2="44">
            <stop offset="0" stop-color="#efcfa2"/>
            <stop offset="0.5" stop-color="#dfb680"/>
            <stop offset="1" stop-color="#c4965d"/>
            </linearGradient>
            </defs>
            <g transform="rotate(-2 30 24)">
            <path d="M13.81 7H46.19C47.81 7 48.5 7.69 48.5 9.31V30.19C48.5 31.81 47.81 32.5 46.19 32.5H13.81C12.19 32.5 11.5 31.81 11.5 30.19V9.31C11.5 7.69 12.19 7 13.81 7Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M16.1 32.2H43.9C44.95 32.2 45.4 32.65 45.4 33.7V33.7C45.4 34.75 44.95 35.2 43.9 35.2H16.1C15.05 35.2 14.6 34.75 14.6 33.7V33.7C14.6 32.65 15.05 32.2 16.1 32.2Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M22 33L16.4 44.2M38 33L43.6 44.2" fill="none" stroke="#fffefb" stroke-width="5.1" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M30 32V41.5" fill="none" stroke="#fffefb" stroke-width="4.7" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M30 8V3.6" fill="none" stroke="#fffefb" stroke-width="5.3" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M30 32V41.5" fill="none" stroke="#a87c48" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M22 33L16.4 44.2M38 33L43.6 44.2" fill="none" stroke="url(#d)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M30 8V3.6" fill="none" stroke="url(#d)" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
            </g>
            """#),
        Part(name: "canvas", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="w" gradientUnits="userSpaceOnUse" x1="0" y1="7" x2="0" y2="32">
            <stop offset="0" stop-color="#fffefc"/>
            <stop offset="1" stop-color="#f3f0eb"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M13.81 7H46.19C47.81 7 48.5 7.69 48.5 9.31V30.19C48.5 31.81 47.81 32.5 46.19 32.5H13.81C12.19 32.5 11.5 31.81 11.5 30.19V9.31C11.5 7.69 12.19 7 13.81 7Z"/>
            </clipPath>
            </defs>
            <g transform="rotate(-2 30 24)">
            <path d="M13.81 7H46.19C47.81 7 48.5 7.69 48.5 9.31V30.19C48.5 31.81 47.81 32.5 46.19 32.5H13.81C12.19 32.5 11.5 31.81 11.5 30.19V9.31C11.5 7.69 12.19 7 13.81 7Z" fill="url(#w)"/>
            <path d="M13.81 7H46.19C47.81 7 48.5 7.69 48.5 9.31V30.19C48.5 31.81 47.81 32.5 46.19 32.5H13.81C12.19 32.5 11.5 31.81 11.5 30.19V9.31C11.5 7.69 12.19 7 13.81 7Z" fill="none" stroke="#000" stroke-opacity=".13" stroke-width=".45"/>
            <g clip-path="url(#f)">
            <path d="M11 24.5C17 19.5 24 21 29 25.5C33 29 40 28.4 49 23.5V33H11Z" fill="{pale2}"/>
            </g>
            </g>
            """#),
        Part(name: "dot", casts: false, pivot: CGPoint(x: 40.6, y: 13.8), body: #"""
            <g transform="rotate(-2 30 24)">
            <circle cx="40.6" cy="13.8" r="3.5" fill="{deep}"/>
            </g>
            """#),
        Part(name: "stroke", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <g transform="rotate(-2 30 24)">
            <path d="M17 21.6C18.4 12.6 23.2 10.6 24.6 14.4C26 18.4 22.6 24 26.6 24C31 24 30.4 15.4 34.4 16.4C37.2 17.2 35.4 23 42.6 22.2" fill="none" stroke="{main}" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M17.4 19.6C19 13.4 22.4 11.8 23.6 14" fill="none" stroke="#fff" stroke-width="0.6" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.35"/>
            </g>
            """#),
        Part(name: "tray", casts: false, pivot: CGPoint(x: 30, y: 24), body: #"""
            <defs>
            <linearGradient id="d" gradientUnits="userSpaceOnUse" x1="0" y1="32" x2="0" y2="35.4">
            <stop offset="0" stop-color="#efcfa2"/>
            <stop offset="0.5" stop-color="#dfb680"/>
            <stop offset="1" stop-color="#c4965d"/>
            </linearGradient>
            </defs>
            <g transform="rotate(-2 30 24)">
            <path d="M16.1 32.2H43.9C44.95 32.2 45.4 32.65 45.4 33.7V33.7C45.4 34.75 44.95 35.2 43.9 35.2H16.1C15.05 35.2 14.6 34.75 14.6 33.7V33.7C14.6 32.65 15.05 32.2 16.1 32.2Z" fill="url(#d)"/>
            <path d="M15.6 32.9H44.4" stroke="#fff" stroke-opacity=".4" stroke-width=".5"/>
            <rect x="33.4" y="30.7" width="8.6" height="1.5" rx=".5" fill="{main}"/>
            <rect x="31.6" y="30.7" width="2" height="1.5" fill="#b8b4ae"/>
            <path d="M31.7 30.7Q29.4 30.6 28.4 31.5Q29.4 32.2 31.7 32.2Z" fill="{deep}"/>
            </g>
            """#),
    ]

    private static let addParts: [Part] = [
        Part(name: "page", casts: true, pivot: CGPoint(x: 22, y: 40), body: #"""
            <defs>
            <linearGradient id="w" gradientUnits="userSpaceOnUse" x1="0" y1="8" x2="0" y2="40">
            <stop offset="0" stop-color="#fffefc"/>
            <stop offset="1" stop-color="#f1eee9"/>
            </linearGradient>
            </defs>
            <g transform="rotate(-6 22 24)">
            <path d="M14.94 8.6H28.06C31.87 8.6 33.5 10.23 33.5 14.04V34.56C33.5 38.37 31.87 40 28.06 40H14.94C11.13 40 9.5 38.37 9.5 34.56V14.04C9.5 10.23 11.13 8.6 14.94 8.6Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M14.94 8.6H28.06C31.87 8.6 33.5 10.23 33.5 14.04V34.56C33.5 38.37 31.87 40 28.06 40H14.94C11.13 40 9.5 38.37 9.5 34.56V14.04C9.5 10.23 11.13 8.6 14.94 8.6Z" fill="url(#w)"/>
            <path d="M14.94 8.6H28.06C31.87 8.6 33.5 10.23 33.5 14.04V34.56C33.5 38.37 31.87 40 28.06 40H14.94C11.13 40 9.5 38.37 9.5 34.56V14.04C9.5 10.23 11.13 8.6 14.94 8.6Z" fill="none" stroke="#000" stroke-opacity=".12" stroke-width=".45"/>
            <rect x="13" y="13" width="9.6" height="2" rx="1" fill="#33302c"/>
            <rect x="13" y="17.6" width="11" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="13" y="20.4" width="9.4" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="13" y="23.2" width="11" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="13" y="26" width="10" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            <rect x="13" y="28.8" width="6" height="1.15" rx="0.57" fill="#8f8a84" fill-opacity="0.75"/>
            </g>
            """#),
        Part(name: "sheet", casts: true, pivot: CGPoint(x: 38, y: 42), body: #"""
            <defs>
            <linearGradient id="m" gradientUnits="userSpaceOnUse" x1="0" y1="8" x2="0" y2="40">
            <stop offset="0" stop-color="{hi}"/>
            <stop offset="0.45" stop-color="{main}"/>
            <stop offset="1" stop-color="{lo}"/>
            </linearGradient>
            <clipPath id="f">
            <path d="M32.74 7.6H43.66C48.8 7.6 51 9.8 51 14.94V32.86C51 38 48.8 40.2 43.66 40.2H32.74C27.6 40.2 25.4 38 25.4 32.86V14.94C25.4 9.8 27.6 7.6 32.74 7.6Z"/>
            </clipPath>
            </defs>
            <g transform="rotate(5 38 24)">
            <path d="M32.74 7.6H43.66C48.8 7.6 51 9.8 51 14.94V32.86C51 38 48.8 40.2 43.66 40.2H32.74C27.6 40.2 25.4 38 25.4 32.86V14.94C25.4 9.8 27.6 7.6 32.74 7.6Z" fill="#fffefb" stroke="#fffefb" stroke-width="2.7" stroke-linejoin="round"/>
            <path d="M32.74 7.6H43.66C48.8 7.6 51 9.8 51 14.94V32.86C51 38 48.8 40.2 43.66 40.2H32.74C27.6 40.2 25.4 38 25.4 32.86V14.94C25.4 9.8 27.6 7.6 32.74 7.6Z" fill="url(#m)"/>
            <g clip-path="url(#f)">
            <path d="M32.74 7.6H43.66C48.8 7.6 51 9.8 51 14.94V32.86C51 38 48.8 40.2 43.66 40.2H32.74C27.6 40.2 25.4 38 25.4 32.86V14.94C25.4 9.8 27.6 7.6 32.74 7.6Z" transform="translate(0 .4)" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width=".8"/>
            </g>
            </g>
            """#),
        Part(name: "plus", casts: false, pivot: CGPoint(x: 38, y: 42), body: #"""
            <g transform="rotate(5 38 24)">
            <path d="M38.2 18.2V29.6M32.5 23.9H43.9" fill="none" stroke="{onmain}" stroke-width="3.1" stroke-linecap="round" stroke-linejoin="round"/>
            </g>
            """#),
    ]
}
