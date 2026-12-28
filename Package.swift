// swift-tools-version: 5.9
import PackageDescription
let package = Package(name:"RiffCore",targets:[
    .target(name:"Riff",path:"Riff",exclude:["RiffApp.swift","Music.swift","Collections.swift","QRLogin.swift","Wave.swift","Devices.swift","riff_mark.png","Assets","Vinyl.swift","Deck.swift"],sources:["Library.swift"]),
    .testTarget(name:"CoreTests",dependencies:["Riff"],path:"Tests")
])
