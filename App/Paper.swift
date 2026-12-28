import SwiftUI
import SafariServices

struct Paper: View {
    @EnvironmentObject var edition: Edition
    @State private var managing = false
    @State private var section = "Latest"
    @State private var filter: URL?
    @State private var query = ""
    @State private var searching = false
    @State private var article: Story?
    @Environment(\.dynamicTypeSize) private var size
    var archive: Archive { edition.archive }
    var rows: [Story] {
        archive.stories.filter { s in
            (section != "Saved" || archive.saved.contains(s.id)) &&
            (section != "Unread" || !archive.read.contains(s.id)) &&
            (filter == nil || s.source == filter) &&
            (query.isEmpty || (s.title + " " + s.summary).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    header
                    if searching {
                        TextField("Search headlines and excerpts",text:$query)
                            .textFieldStyle(.roundedBorder)
                    }
                    if edition.busy { ProgressView().frame(maxWidth:.infinity) }
                    if !edition.warning.isEmpty { Text(edition.warning) }
                    if !archive.failures.isEmpty {
                        Button("Some sources couldn’t refresh. Review sources") { managing = true }.font(.footnote)
                    }
                    let stories = rows
                    if stories.isEmpty {
                        VStack(spacing:16) {
                            Text(archive.sources.isEmpty ? "Make it your paper." : "No matching stories")
                                .font(.system(.title,design:.serif,weight:.bold))
                            if archive.sources.isEmpty {
                                Text("Choose the publications you want to read each morning.")
                                    .foregroundStyle(.secondary)
                                Button("Add a publication") { managing = true }
                                    .padding().background(Color.primary).foregroundStyle(Color(uiColor:.systemBackground))
                            } else {
                                Button("Show all stories") { section = "Latest"; filter = nil; query = "" }
                            }
                        }.multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,62)
                    } else {
                        story(stories[0],lead:true)
                        if stories.count >= 3 && !size.isAccessibilitySize {
                            Divider()
                            HStack(alignment:.top,spacing:14) {
                                story(stories[1],compact:true)
                                Divider()
                                story(stories[2],compact:true)
                            }
                        }
                        ForEach(Array(stories.dropFirst(stories.count >= 3 && !size.isAccessibilitySize ? 3 : 1))) { item in
                            Divider()
                            story(item)
                        }
                    }
                }.padding(.horizontal,19).padding(.bottom,32)
            }
            .refreshable { await edition.refresh(force:true) }
            .toolbar {
                ToolbarItem(placement:.topBarLeading) {
                    Button("Sources",systemImage:"plus") { managing = true }.labelStyle(.titleAndIcon)
                }
                ToolbarItemGroup(placement:.topBarTrailing) {
                    Button("Search",systemImage:"magnifyingglass") { searching.toggle(); query = "" }
                    Menu {
                        Button("All publications") { filter = nil }
                        ForEach(archive.sources,id:\.self) { source in
                            Button(source.absoluteString) { filter = source }
                        }
                    } label: { Image(systemName:"line.3.horizontal.decrease.circle") }
                    .accessibilityLabel("Filter by publication")
                }
            }
            .sheet(isPresented:$managing,onDismiss:{ if let filter, !archive.sources.contains(filter) { self.filter = nil } }) { Sources() }
            .sheet(item:$article) { item in Browser(url:item.url).ignoresSafeArea() }
        }
    }
    var header: some View {
        VStack(spacing:8) {
            Text("MYnews").font(.custom("BodoniSvtyTwoITCTT-Bold",size:64,relativeTo:.largeTitle))
                .tracking(-3).lineLimit(1).minimumScaleFactor(0.6)
            Rectangle().frame(height:2)
            HStack {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month().day().year()).uppercased())
                Spacer()
                if let filter { Button((filter.host ?? "") + " ×") { self.filter = nil } }
                else if let last = archive.last { Text(last,style:.time) }
                else { Text("DAILY EDITION") }
            }.font(.caption2.monospaced())
            Rectangle().frame(height:0.6)
            HStack {
                ForEach(["Latest","Unread","Saved"],id:\.self) { name in
                    Button { section = name } label: {
                        Text(name.uppercased()).tracking(1.4).font(.caption.bold())
                            .frame(maxWidth:.infinity,minHeight:35)
                            .overlay(alignment:.bottom) { if section == name { Rectangle().frame(height:2) } }
                    }.opacity(section == name ? 1 : 0.55)
                }
            }
        }
    }
    func story(_ s:Story,lead:Bool = false,compact:Bool = false) -> some View {
        let marked = archive.saved.contains(s.id)
        return VStack(alignment:.leading,spacing:5) {
            HStack {
                Text(s.paper.uppercased()).font(.caption2.bold()).lineLimit(2)
                Spacer()
                Button {
                    if marked { edition.archive.saved.remove(s.id) } else { edition.archive.saved.insert(s.id) }
                    edition.merge([])
                } label: {
                    Image(systemName:marked ? "bookmark.fill" : "bookmark").frame(width:36,height:40)
                }.accessibilityLabel(marked ? "Remove bookmark" : "Save story")
            }
            Button {
                edition.archive.read.insert(s.id)
                edition.persist()
                article = s
            } label: {
                VStack(alignment:.leading,spacing:8) {
                    Text(s.title).font(.system(lead ? .largeTitle : compact ? .headline : .title2,design:.serif,weight:.bold))
                        .fixedSize(horizontal:false,vertical:true)
                    if !s.summary.isEmpty {
                        Text(s.summary).font(.system(compact ? .subheadline : .body,design:.serif))
                            .lineSpacing(3).lineLimit(lead ? 5 : 3)
                    }
                    Text(s.date,format:.dateTime.month().day().hour().minute()).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }.multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                    .opacity(archive.read.contains(s.id) ? 0.55 : 1)
            }.buttonStyle(.plain)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct Browser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context:Context) -> SFSafariViewController {
        let options = SFSafariViewController.Configuration()
        options.entersReaderIfAvailable = true
        let reader = SFSafariViewController(url:url,configuration:options)
        reader.preferredControlTintColor = .label
        return reader
    }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context) {}
}

struct Sources: View {
    @EnvironmentObject var edition: Edition
    @Environment(\.dismiss) var dismiss
    @State private var address = ""
    @State private var errorText = ""
    @State private var working = false
    var body: some View {
        NavigationStack {
            List {
                Section("Website or RSS / Atom feed") {
                    TextField("example.com",text:$address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if working { ProgressView() }
                    else { Button("Add publication") { add(address) }.disabled(address.isEmpty) }
                    if !errorText.isEmpty { Text(errorText).font(.footnote) }
                }
                Section("My publications") {
                    ForEach(edition.archive.sources,id:\.self) { source in
                        VStack(alignment:.leading) {
                            Text(source.host ?? "").bold()
                            Text(source.absoluteString).font(.caption).foregroundStyle(.secondary)
                            if edition.archive.failures.contains(source) { Text("Refresh failed · showing cached stories").font(.caption) }
                        }.swipeActions { Button("Remove",role:.destructive) { edition.remove(source) } }
                    }
                }
                Section("Try a feed") {
                    Button("BBC · World") { add("https://feeds.bbci.co.uk/news/world/rss.xml") }
                    Button("NASA · News") { add("https://www.nasa.gov/feed/") }
                }.disabled(working)
                Section {
                    Text("MYnews checks for updates when you open the app and requests a daily background refresh. Timing depends on iOS. Pull down to refresh anytime.")
                    Text("Subscriptions, bookmarks and reading history stay on this device. Loading feeds and opening stories connects directly to publishers. Their privacy and subscription terms apply.")
                }.font(.footnote).foregroundStyle(.secondary)
            }.navigationTitle("Sources")
                .toolbar { Button("Done") { dismiss() } }
        }
    }
    func add(_ value:String) {
        working = true
        errorText = ""
        Task {
            defer { working = false }
            do { try await edition.add(value); address = "" }
            catch { errorText = error.localizedDescription }
        }
    }
}
