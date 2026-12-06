import SwiftUI
import MapKit
import CoreLocation

struct ContentView: View {
    @State private var locationManager = LocationManager()
    @State private var viewModel = GameViewModel()
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var showCollectionSheet = false
    @State private var showProposalSheet = false
    @State private var showDebugControls = false
    @State private var hasInitialSpawn = false

    var body: some View {
        ZStack(alignment: .top) {
            mapLayer
            VStack(spacing: 12) {
                hudHeader
                if let banner = viewModel.lastCollectedBanner {
                    collectedToast(banner)
                }
                Spacer()
                if showDebugControls {
                    debugPad
                }
                targetSpotCard
            }
            .padding()
        }
        .onAppear {
            locationManager.requestPermission()
        }
        .onChange(of: locationManager.effectiveLocation) { _, newLocation in
            guard let loc = newLocation else { return }
            if !hasInitialSpawn {
                hasInitialSpawn = true
                viewModel.refreshSpots(around: loc)
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: loc.coordinate,
                        latitudinalMeters: 600,
                        longitudinalMeters: 600
                    )
                )
            }
        }
        .sheet(isPresented: $showCollectionSheet) {
            CollectionView(
                stats: viewModel.stats,
                onReset: { viewModel.resetStats() }
            )
        }
        .sheet(isPresented: $showProposalSheet) {
            SpotProposalView(
                viewModel: viewModel,
                playerLocation: locationManager.effectiveLocation
            )
        }
        .alert("レベルアップ！", isPresented: $viewModel.didLevelUp) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("探索レベルが Lv.\(viewModel.stats.level) になりました！")
        }
    }

    private var mapLayer: some View {
        Map(position: $cameraPosition, selection: $viewModel.selectedSpotID) {
            if !locationManager.isSimulationMode {
                UserAnnotation()
            } else if let simLoc = locationManager.effectiveLocation {
                Annotation("あなた（仮想）", coordinate: simLoc.coordinate) {
                    ZStack {
                        Circle()
                            .fill(.blue.opacity(0.25))
                            .frame(width: 34, height: 34)
                        Circle()
                            .fill(.blue)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                    }
                }
            }

            if let playerLoc = locationManager.effectiveLocation {
                MapCircle(
                    center: playerLoc.coordinate,
                    radius: viewModel.collectRadiusMeters
                )
                .foregroundStyle(.blue.opacity(0.10))
                .stroke(.blue.opacity(0.5), lineWidth: 1.5)
            }

            ForEach(viewModel.spots) { spot in
                Annotation(spot.placeName, coordinate: spot.coordinate) {
                    SpotPinView(
                        spot: spot,
                        isSelected: viewModel.selectedSpotID == spot.id,
                        isInRange: viewModel.canCollect(spot, from: locationManager.effectiveLocation)
                    )
                }
                .tag(spot.id)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .ignoresSafeArea()
    }

    private var hudHeader: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Lv.\(viewModel.stats.level)")
                        .font(.headline.bold())
                        .foregroundStyle(.primary)
                    Text("\(viewModel.stats.totalScore) pt")
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(.orange)
                }
                ProgressView(value: viewModel.stats.levelProgress)
                    .tint(.teal)
                    .frame(width: 110)
            }

            Spacer()

            Button {
                locationManager.enableSimulationFallbackIfNeeded()
                showProposalSheet = true
            } label: {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(.purple)
                    .padding(9)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("パソストップをAI申請")

            Button {
                if let loc = locationManager.effectiveLocation {
                    Task {
                        await viewModel.scanNearbyPlacesWithAI(around: loc)
                    }
                } else {
                    locationManager.enableSimulationFallbackIfNeeded()
                }
            } label: {
                Group {
                    if viewModel.isScanningAI {
                        ProgressView()
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.headline)
                    }
                }
                .padding(9)
                .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("周辺をAIスキャン")

            Button {
                showCollectionSheet = true
            } label: {
                Image(systemName: "books.vertical.fill")
                    .font(.headline)
                    .padding(9)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("図鑑を開く")

            Button {
                locationManager.enableSimulationFallbackIfNeeded()
                withAnimation(.spring) {
                    showDebugControls.toggle()
                }
            } label: {
                Image(systemName: showDebugControls ? "gamecontroller.fill" : "gamecontroller")
                    .font(.headline)
                    .foregroundStyle(locationManager.isSimulationMode ? .blue : .primary)
                    .padding(9)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("テスト移動パッド")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
    }

    private func collectedToast(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.green.gradient, in: Capsule())
            .shadow(radius: 6)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    if viewModel.lastCollectedBanner == text {
                        withAnimation {
                            viewModel.lastCollectedBanner = nil
                        }
                    }
                }
            }
    }

    private var targetSpotCard: some View {
        Group {
            if let spot = viewModel.targetSpot(for: locationManager.effectiveLocation) {
                let dist = viewModel.distance(from: locationManager.effectiveLocation, to: spot)
                let inRange = viewModel.canCollect(spot, from: locationManager.effectiveLocation)

                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(spot.item.rarity.color.opacity(0.18))
                                .frame(width: 48, height: 48)
                            Image(systemName: spot.isPasoStop ? "mappin.and.ellipse" : spot.item.symbolName)
                                .font(.title2)
                                .foregroundStyle(spot.item.rarity.color)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(spot.placeName)
                                    .font(.headline)
                                    .lineLimit(1)
                                if spot.isPasoStop {
                                    Text("パソストップ")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.purple.opacity(0.2))
                                        .foregroundStyle(.purple)
                                        .clipShape(Capsule())
                                }
                                Text(spot.item.rarity.rawValue)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(spot.item.rarity.color.opacity(0.2))
                                    .foregroundStyle(spot.item.rarity.color)
                                    .clipShape(Capsule())
                            }
                            if let dist {
                                Text(String(format: "あと %.0f m（%@）", dist, inRange ? "取得圏内！" : "50m以内で取得"))
                                    .font(.subheadline)
                                    .foregroundStyle(inRange ? .green : .secondary)
                            } else {
                                Text("現在地を取得中...")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if let aiReason = spot.aiReason {
                                Text("AI認定: \(aiReason)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }

                        Spacer()

                        Button {
                            if let loc = locationManager.effectiveLocation {
                                cameraPosition = .region(
                                    MKCoordinateRegion(
                                        center: loc.coordinate,
                                        latitudinalMeters: 500,
                                        longitudinalMeters: 500
                                    )
                                )
                            }
                        } label: {
                            Image(systemName: "location.fill")
                                .padding(10)
                                .background(Color.secondary.opacity(0.15), in: Circle())
                        }
                    }

                    Button {
                        viewModel.collect(spot, from: locationManager.effectiveLocation)
                    } label: {
                        Text(inRange ? "トレジャーをゲット！（+\(spot.item.scoreReward)pt）" : "近づいてゲット（半径50m以内）")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(inRange ? spot.item.rarity.color : .gray)
                    .disabled(!inRange)
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            } else {
                VStack(spacing: 8) {
                    Text("位置情報を待機中...")
                        .font(.headline)
                    Text("位置情報の許可をオンにするか、右上のゲームパッドアイコンでテストモードを試せます。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private var debugPad: some View {
        VStack(spacing: 6) {
            Text("テスト移動モード（シミュレータ/屋内用）")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("← 西へ25m") {
                    locationManager.moveSimulatedBy(metersNorth: 0, metersEast: -25)
                }
                VStack(spacing: 6) {
                    Button("↑ 北へ25m") {
                        locationManager.moveSimulatedBy(metersNorth: 25, metersEast: 0)
                    }
                    Button("↓ 南へ25m") {
                        locationManager.moveSimulatedBy(metersNorth: -25, metersEast: 0)
                    }
                }
                Button("→ 東へ25m") {
                    locationManager.moveSimulatedBy(metersNorth: 0, metersEast: 25)
                }
            }
            .font(.caption.bold())
            .buttonStyle(.bordered)
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SpotPinView: View {
    let spot: MapSpot
    let isSelected: Bool
    let isInRange: Bool

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(spot.item.rarity.color.gradient)
                    .frame(width: isSelected ? 42 : 34, height: isSelected ? 42 : 34)
                    .shadow(color: spot.item.rarity.color.opacity(0.5), radius: isInRange ? 8 : 3)
                Image(systemName: spot.isPasoStop ? "mappin.and.ellipse" : spot.item.symbolName)
                    .font(isSelected ? .body : .caption)
                    .foregroundStyle(.white)
            }
            .overlay(
                Circle()
                    .stroke(isInRange ? Color.green : Color.white, lineWidth: isInRange ? 3 : 2)
            )
            .scaleEffect(isSelected ? 1.12 : 1.0)
        }
        .animation(.spring(response: 0.25), value: isSelected)
    }
}
