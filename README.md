# yolonavigator
I-powered real-time object detection and spatial orientation assistant for the visually impaired
# YoloNavigator 🧭👁️

iOS AI-Powered Real-Time Object Detection & Spatial Orientation Assistant for the Visually Impaired

YoloNavigator is a native iOS application built with Swift and YOLO11s (CoreML / Vision) designed to help visually impaired individuals in Tajikistan navigate their surroundings safely and independently. Using the iPhone camera, the app analyzes the environment in real time, detects obstacles, and provides immediate Russian voice guidance (e.g., "Путь свободен").


 Key Features
real-Time Object Analysis: Powered by YOLO11s and Apple's Vision / CoreML frameworks for low-latency on-device object detection.
  Spatial Orientation Guidance: Evaluates path clearance and obstacle positions (left, center, right, and relative proximity) to assist with safe movement.
  Instant Voice Feedback: Delivers clear spoken navigation cues using iOS speech synthesis (`AVFoundation`).
  Privacy-First On-Device Processing: Built with user data security in mind—all camera frames are processed locally on the iPhone without sending visual data to external servers.

 Tech Stack
 Platform: iOS (Swift / SwiftUI)
Computer Vision & AI:YOLO11s, CoreML, Vision Framework
Audio & Camera:AVFoundation

