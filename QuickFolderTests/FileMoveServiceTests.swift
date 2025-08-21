import XCTest
@testable import QuickFolder

class FileMoveServiceTests: XCTestCase {
    var fileMoveService: FileMoveService!
    var tempDirectory: URL!
    
    override func setUp() {
        super.setUp()
        fileMoveService = FileMoveService.shared
        
        // Create temporary directory for testing
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickFolderTests")
            .appendingPathComponent(UUID().uuidString)
        
        try! FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }
    
    override func tearDown() {
        // Clean up temp directory
        try? FileManager.default.removeItem(at: tempDirectory)
        fileMoveService = nil
        tempDirectory = nil
        super.tearDown()
    }
    
    func testCheckForCollision() {
        // Create a test file
        let testFile = tempDirectory.appendingPathComponent("test.txt")
        try! "test content".write(to: testFile, atomically: true, encoding: .utf8)
        
        // Check collision with existing file
        XCTAssertTrue(fileMoveService.checkForCollision(fileName: "test.txt", in: tempDirectory))
        
        // Check collision with non-existing file
        XCTAssertFalse(fileMoveService.checkForCollision(fileName: "nonexistent.txt", in: tempDirectory))
    }
    
    func testGenerateUniqueFileName() {
        // Create test files
        let testFile1 = tempDirectory.appendingPathComponent("test.txt")
        let testFile2 = tempDirectory.appendingPathComponent("test (1).txt")
        
        try! "content1".write(to: testFile1, atomically: true, encoding: .utf8)
        try! "content2".write(to: testFile2, atomically: true, encoding: .utf8)
        
        // Generate unique name
        let uniqueName = fileMoveService.generateUniqueFileName(for: "test.txt", in: tempDirectory)
        XCTAssertEqual(uniqueName, "test (2).txt")
        
        // Test with file without extension
        let noExtFile = tempDirectory.appendingPathComponent("README")
        try! "readme content".write(to: noExtFile, atomically: true, encoding: .utf8)
        
        let uniqueNoExt = fileMoveService.generateUniqueFileName(for: "README", in: tempDirectory)
        XCTAssertEqual(uniqueNoExt, "README (1)")
    }
    
    func testMoveFileSuccess() {
        // Create source file
        let sourceFile = tempDirectory.appendingPathComponent("source.txt")
        try! "source content".write(to: sourceFile, atomically: true, encoding: .utf8)
        
        // Create destination directory
        let destDir = tempDirectory.appendingPathComponent("destination")
        try! FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        
        let expectation = self.expectation(description: "Move file")
        
        fileMoveService.moveFile(from: sourceFile, to: destDir) { result in
            switch result {
            case .success(let newURL):
                XCTAssertEqual(newURL.lastPathComponent, "source.txt")
                XCTAssertTrue(FileManager.default.fileExists(atPath: newURL.path))
                XCTAssertFalse(FileManager.default.fileExists(atPath: sourceFile.path))
                
                // Verify content
                let content = try! String(contentsOf: newURL)
                XCTAssertEqual(content, "source content")
                
            case .failure(let error):
                XCTFail("Move should have succeeded: \(error)")
                
            case .collision(_):
                XCTFail("No collision expected")
            }
            
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 5.0)
    }
    
    func testMoveFileCollision() {
        // Create source file
        let sourceFile = tempDirectory.appendingPathComponent("source.txt")
        try! "source content".write(to: sourceFile, atomically: true, encoding: .utf8)
        
        // Create destination directory with existing file
        let destDir = tempDirectory.appendingPathComponent("destination")
        try! FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        
        let existingFile = destDir.appendingPathComponent("source.txt")
        try! "existing content".write(to: existingFile, atomically: true, encoding: .utf8)
        
        let expectation = self.expectation(description: "Move file with collision")
        
        fileMoveService.moveFile(from: sourceFile, to: destDir, resolution: .keepBoth) { result in
            switch result {
            case .success(let newURL):
                // Should create "source (1).txt"
                XCTAssertEqual(newURL.lastPathComponent, "source (1).txt")
                XCTAssertTrue(FileManager.default.fileExists(atPath: newURL.path))
                XCTAssertFalse(FileManager.default.fileExists(atPath: sourceFile.path))
                
                // Original file should still exist
                XCTAssertTrue(FileManager.default.fileExists(atPath: existingFile.path))
                
                // Verify contents
                let newContent = try! String(contentsOf: newURL)
                let existingContent = try! String(contentsOf: existingFile)
                XCTAssertEqual(newContent, "source content")
                XCTAssertEqual(existingContent, "existing content")
                
            case .failure(let error):
                XCTFail("Move should have succeeded: \(error)")
                
            case .collision(_):
                XCTFail("Collision should have been resolved")
            }
            
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 5.0)
    }
    
    func testMoveFileReplace() {
        // Create source file
        let sourceFile = tempDirectory.appendingPathComponent("source.txt")
        try! "new content".write(to: sourceFile, atomically: true, encoding: .utf8)
        
        // Create destination directory with existing file
        let destDir = tempDirectory.appendingPathComponent("destination")
        try! FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        
        let existingFile = destDir.appendingPathComponent("source.txt")
        try! "old content".write(to: existingFile, atomically: true, encoding: .utf8)
        
        let expectation = self.expectation(description: "Move file with replace")
        
        fileMoveService.moveFile(from: sourceFile, to: destDir, resolution: .replace) { result in
            switch result {
            case .success(let newURL):
                XCTAssertEqual(newURL.lastPathComponent, "source.txt")
                XCTAssertTrue(FileManager.default.fileExists(atPath: newURL.path))
                XCTAssertFalse(FileManager.default.fileExists(atPath: sourceFile.path))
                
                // Content should be from source file
                let content = try! String(contentsOf: newURL)
                XCTAssertEqual(content, "new content")
                
            case .failure(let error):
                XCTFail("Move should have succeeded: \(error)")
                
            case .collision(_):
                XCTFail("Collision should have been resolved")
            }
            
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 5.0)
    }
    
    func testUpdateItemBookmark() {
        // Create a test file
        let testFile = tempDirectory.appendingPathComponent("test.txt")
        try! "test content".write(to: testFile, atomically: true, encoding: .utf8)
        
        // Create a QuickItem
        let originalBookmark = "original-bookmark".data(using: .utf8)!
        var item = QuickItem(
            displayName: "old-name.txt",
            bookmarkData: originalBookmark,
            resolvedURL: nil
        )
        
        // Update bookmark
        let success = fileMoveService.updateItemBookmark(&item, newURL: testFile)
        
        XCTAssertTrue(success)
        XCTAssertEqual(item.displayName, "test.txt")
        XCTAssertEqual(item.lastResolvedURL, testFile)
        XCTAssertNotEqual(item.bookmarkData, originalBookmark)
    }
    
    func testMoveMultipleFiles() {
        // Create source files
        let sourceFile1 = tempDirectory.appendingPathComponent("file1.txt")
        let sourceFile2 = tempDirectory.appendingPathComponent("file2.txt")
        
        try! "content1".write(to: sourceFile1, atomically: true, encoding: .utf8)
        try! "content2".write(to: sourceFile2, atomically: true, encoding: .utf8)
        
        // Create destination directory
        let destDir = tempDirectory.appendingPathComponent("destination")
        try! FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        
        let expectation = self.expectation(description: "Move multiple files")
        
        fileMoveService.moveFiles(from: [sourceFile1, sourceFile2], to: destDir) { results in
            XCTAssertEqual(results.count, 2)
            
            for (sourceURL, result) in results {
                switch result {
                case .success(let newURL):
                    XCTAssertTrue(FileManager.default.fileExists(atPath: newURL.path))
                    XCTAssertFalse(FileManager.default.fileExists(atPath: sourceURL.path))
                    
                case .failure(let error):
                    XCTFail("Move should have succeeded for \(sourceURL): \(error)")
                    
                case .collision(_):
                    XCTFail("No collision expected for \(sourceURL)")
                }
            }
            
            expectation.fulfill()
        }
        
        waitForExpectations(timeout: 5.0)
    }
}