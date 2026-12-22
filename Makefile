# Convenience targets. Requires Xcode 16+ and XcodeGen (brew install xcodegen).
.PHONY: project app cli release clean rules

project:            ## Generate MacHousekeeper.xcodeproj from project.yml
	xcodegen generate

app: project        ## Build the app (Debug)
	xcodebuild -project MacHousekeeper.xcodeproj -scheme MacHousekeeper -configuration Debug -derivedDataPath .build/xcode build

release: project    ## Build the app (Release)
	xcodebuild -project MacHousekeeper.xcodeproj -scheme MacHousekeeper -configuration Release -derivedDataPath .build/xcode build

cli:                ## Build the `cleaner` command-line tool
	swift build -c release --product cleaner
	@echo "Binary: .build/release/cleaner"

rules: cli          ## Validate all bundled rules
	.build/release/cleaner rules

clean:
	rm -rf .build MacHousekeeper.xcodeproj
