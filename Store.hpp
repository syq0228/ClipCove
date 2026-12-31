#include "core/HistoryService.hpp"
#include "core/SystemClock.hpp"
#include <sqlite3.h>
#include <algorithm>
#include <unordered_map>
#include <cstring>
#include <stdexcept>
using namespace copyclip::core;
struct Query {
    sqlite3_stmt *s=nullptr;
    Query(sqlite3 *db,const char *sql){
        if(sqlite3_prepare_v2(db,sql,-1,&s,nullptr)!=SQLITE_OK) throw std::runtime_error(sqlite3_errmsg(db));
    }
    ~Query(){ sqlite3_finalize(s); }
    void bind(int n,const std::string &v){sqlite3_bind_text(s,n,v.data(),int(v.size()),SQLITE_TRANSIENT);}
    bool step(){
        int rc=sqlite3_step(s);
        if(rc!=SQLITE_DONE && rc!=SQLITE_ROW) throw std::runtime_error(sqlite3_errmsg(sqlite3_db_handle(s)));
        return rc==SQLITE_ROW;
    }
    std::string text(int n){return {reinterpret_cast<const char*>(sqlite3_column_text(s,n)),size_t(sqlite3_column_bytes(s,n))};}
};
struct Store final: HistoryRepository {
    sqlite3 *db=nullptr;
    Store(const char *path){
        if(sqlite3_open(path,&db)!=SQLITE_OK) throw std::runtime_error("open");
        sqlite3_busy_timeout(db,1000);
        Query(db,"PRAGMA secure_delete=ON").step();
        Query(db,"CREATE TABLE IF NOT EXISTS clips(k TEXT PRIMARY KEY, html TEXT, img BLOB,w INT,h INT,tm REAL,pin INT,kind INT)").step();
        // Keep original RTF bytes out of all() and compatible with older clients.
        Query(db,"CREATE TABLE IF NOT EXISTS clip_rtf(k TEXT PRIMARY KEY, data BLOB NOT NULL)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS clip_rtf_cleanup AFTER DELETE ON clips "
                 "BEGIN DELETE FROM clip_rtf WHERE k=OLD.k; END").step();
        Query(db,"CREATE TABLE IF NOT EXISTS clip_heights(k TEXT PRIMARY KEY, points INTEGER NOT NULL)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS clip_height_cleanup AFTER DELETE ON clips "
                 "BEGIN DELETE FROM clip_heights WHERE k=OLD.k; END").step();
        Query(db,"CREATE TABLE IF NOT EXISTS clip_grid(k TEXT PRIMARY KEY, grid_w INTEGER, grid_cols INTEGER)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS clip_grid_cleanup AFTER DELETE ON clips "
                 "BEGIN DELETE FROM clip_grid WHERE k=OLD.k; END").step();
        Query(db,"CREATE TABLE IF NOT EXISTS image_sources(k TEXT PRIMARY KEY, path TEXT NOT NULL)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS image_sources_cleanup AFTER DELETE ON clips "
                 "BEGIN DELETE FROM image_sources WHERE k=OLD.k; END").step();
        Query(db,"CREATE INDEX IF NOT EXISTS clips_order ON clips(pin DESC,tm DESC)").step();
        Query(db,"CREATE TABLE IF NOT EXISTS source_stamps(k TEXT PRIMARY KEY, stamp TEXT)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS stamp_cleanup AFTER DELETE ON clips BEGIN DELETE FROM source_stamps WHERE k=OLD.k; END").step();
        Query(db,"CREATE TABLE IF NOT EXISTS preview_modes(k TEXT PRIMARY KEY, mode TEXT)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS preview_cleanup AFTER DELETE ON clips BEGIN DELETE FROM preview_modes WHERE k=OLD.k; END").step();
        Query(db,"CREATE TABLE IF NOT EXISTS clip_apps(k TEXT PRIMARY KEY, app TEXT NOT NULL)").step();
        Query(db,"CREATE TRIGGER IF NOT EXISTS clip_apps_cleanup AFTER DELETE ON clips BEGIN DELETE FROM clip_apps WHERE k=OLD.k; END").step();
        // Namespace legacy image keys atomically, including dependent metadata.
        Query(db,"BEGIN IMMEDIATE").step();
        try{
            for(const char *table:{"image_sources","clip_heights","clip_grid","clips"}){
                std::string sql=std::string("UPDATE ")+table+
                  " SET k=char(0)||'img:'||k WHERE k IN (SELECT k FROM clips WHERE kind=? AND length(k)=16)";
                Query q(db,sql.c_str());sqlite3_bind_int(q.s,1,int(ClipKind::Image));q.step();
            }
            Query(db,"COMMIT").step();
        }catch(...){sqlite3_exec(db,"ROLLBACK",nullptr,nullptr,nullptr);sqlite3_close(db);throw;}
    }
    NSString *mode(const std::string &key) const {
        Query q(db,"SELECT mode FROM preview_modes WHERE k=?");q.bind(1,key);
        return q.step()?[NSString stringWithUTF8String:q.text(0).c_str()]:nil;
    }
    void setMode(const std::string &key,NSString *mode){
        if(!mode.length){Query q(db,"DELETE FROM preview_modes WHERE k=?");q.bind(1,key);q.step();return;}
        Query q(db,"INSERT OR REPLACE INTO preview_modes SELECT k,? FROM clips WHERE k=?");
        q.bind(1,mode.UTF8String);q.bind(2,key);q.step();
    }
    NSString *sourceApp(const std::string &key) const{
        Query q(db,"SELECT app FROM clip_apps WHERE k=?");q.bind(1,key);
        return q.step()?[NSString stringWithUTF8String:q.text(0).c_str()]:nil;
    }
    void setSourceApp(const std::string &key,NSString *app){
        if(!app.length)return;
        Query q(db,"INSERT OR REPLACE INTO clip_apps SELECT k,? FROM clips WHERE k=?");
        q.bind(1,app.UTF8String);q.bind(2,key);q.step();
    }
    int pinnedCount() const override{
        Query q(db,"SELECT count(*) FROM clips WHERE pin=1");q.step();return sqlite3_column_int(q.s,0);
    }
    void trim(int limit) override{
        if(limit==INT_MAX)return;
        // Legacy all-pinned histories retain every pin plus one rolling slot.
        int slots=std::max(1,limit-pinnedCount());
        Query q(db,"DELETE FROM clips WHERE rowid IN (SELECT rowid FROM clips WHERE pin=0 ORDER BY tm DESC,rowid DESC LIMIT -1 OFFSET ?)");
        sqlite3_bind_int(q.s,1,slots);q.step();
    }
    std::optional<ClipboardEntry> lookup(const std::string &key) const override{
        Query q(db,"SELECT kind,pin,COALESCE(points,64),grid_w,grid_cols FROM clips LEFT JOIN clip_heights USING(k) LEFT JOIN clip_grid USING(k) WHERE k=?");
        q.bind(1,key);if(!q.step())return std::nullopt;
        ClipboardEntry e;e.kind=ClipKind(sqlite3_column_int(q.s,0));e.pinned=sqlite3_column_int(q.s,1);
        e.previewHeight=sqlite3_column_int(q.s,2);e.gridWidth=sqlite3_column_int(q.s,3);e.gridColumns=sqlite3_column_int(q.s,4);
        return e;
    }
    NSString *sourcePath(const std::string &key){
        Query q(db,"SELECT path FROM image_sources WHERE k=?");q.bind(1,key);
        if(!q.step())return nil;
        return [NSString stringWithUTF8String:q.text(0).c_str()];
    }
    static NSString *fileStamp(NSString *path){
        NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
        if(![attrs[NSFileType] isEqual:NSFileTypeRegular])return nil;
        return [NSString stringWithFormat:@"%@:%@:%@:%.9f",attrs[NSFileSystemNumber],attrs[NSFileSystemFileNumber],
                attrs[NSFileSize],[attrs[NSFileModificationDate] timeIntervalSince1970]];
    }
    bool sourceUnchanged(const std::string &key,NSString *path){
        Query q(db,"SELECT stamp FROM source_stamps WHERE k=?");q.bind(1,key);
        if(!q.step())return true; // legacy record
        NSString *stamp=fileStamp(path);
        return stamp && q.text(0)==stamp.UTF8String;
    }
    void setSource(const std::string &key,NSString *path){
        Query remove(db,"DELETE FROM source_stamps WHERE k=?");remove.bind(1,key);remove.step();
        if(!path.length){
            Query q(db,"DELETE FROM image_sources WHERE k=?");q.bind(1,key);q.step();return;
        }
        Query q(db,"INSERT OR REPLACE INTO image_sources SELECT k,? FROM clips WHERE k=? AND kind=?");
        q.bind(1,path.UTF8String);q.bind(2,key);sqlite3_bind_int(q.s,3,int(ClipKind::Image));q.step();
        Query stamp(db,"INSERT INTO source_stamps SELECT k,? FROM image_sources WHERE k=?");
        stamp.bind(1,(fileStamp(path) ?: @"").UTF8String);stamp.bind(2,key);stamp.step();
    }
    void setGrid(const std::string &key,int width,int columns){
        Query q(db,"INSERT OR REPLACE INTO clip_grid SELECT k,?,? FROM clips WHERE k=?");
        sqlite3_bind_int(q.s,1,width);sqlite3_bind_int(q.s,2,columns);q.bind(3,key);q.step();
    }
    void setHeight(const std::string &key, int points){
        if(points==64){
            Query q(db,"DELETE FROM clip_heights WHERE k=?");q.bind(1,key);q.step();
        }else{
            Query q(db,"INSERT OR REPLACE INTO clip_heights(k,points) SELECT k,? FROM clips WHERE k=?");
            sqlite3_bind_int(q.s,1,points);q.bind(2,key);q.step();
        }
    }
    void saveRTF(const std::string &key, NSData *data){
        Query q(db,"INSERT INTO clip_rtf SELECT k,? FROM clips WHERE k=?");
        sqlite3_bind_blob(q.s,1,data.bytes,int(data.length),SQLITE_TRANSIENT);
        q.bind(2,key);q.step();
    }
    NSData *rtf(const std::string &key) const {
        Query q(db,"SELECT data FROM clip_rtf WHERE k=?");q.bind(1,key);
        if(!q.step())return nil;
        return [NSData dataWithBytes:sqlite3_column_blob(q.s,0) length:sqlite3_column_bytes(q.s,0)];
    }
    ~Store(){sqlite3_close(db);}
    void add(const ClipboardEntry &e) override {
        Query q(db,"INSERT INTO clips VALUES(?,?,?,?,?,?,?,?)");
        q.bind(1,e.content);q.bind(2,e.html);
        sqlite3_bind_blob(q.s,3,e.image.data(),int(e.image.size()),SQLITE_TRANSIENT);
        sqlite3_bind_int(q.s,4,e.image_width);sqlite3_bind_int(q.s,5,e.image_height);
        sqlite3_bind_double(q.s,6,std::chrono::duration<double>(e.created_at.time_since_epoch()).count());
        sqlite3_bind_int(q.s,7,e.pinned);sqlite3_bind_int(q.s,8,int(e.kind));q.step();
        if(e.gridWidth || e.gridColumns)setGrid(e.content,e.gridWidth,e.gridColumns);
        if(e.previewHeight!=64)setHeight(e.content,e.previewHeight);
    }
    void remove(const std::string &key) override {
        Query q(db,"DELETE FROM clips WHERE k=?");q.bind(1,key);q.step();
    }
    bool set_pinned(const std::string &key,bool value) override {
        Query q(db,"UPDATE clips SET pin=? WHERE k=?");sqlite3_bind_int(q.s,1,value);q.bind(2,key);q.step();return sqlite3_changes(db)>0;
    }
    void clear_unpinned() override {Query(db,"DELETE FROM clips WHERE pin=0").step();}
    std::string htmlFor(const std::string &key) const {
        Query q(db,"SELECT html FROM clips WHERE k=?");q.bind(1,key);
        return q.step()?q.text(0):std::string{};
    }
    // Avoid loading markup and metadata for every row on each keystroke.
    std::vector<ClipboardEntry> list(NSString *needle) const {
        std::vector<ClipboardEntry> out;
        Query q(db,"SELECT k,w,h,tm,pin,kind FROM clips ORDER BY pin DESC,tm DESC");
        NSString *term=[needle copy];
        const char *ascii=term.UTF8String;
        bool simple=term.length && ascii && strlen(ascii)==term.length && [term canBeConvertedToEncoding:NSASCIIStringEncoding];
        while(q.step()){
            auto kind=ClipKind(sqlite3_column_int(q.s,5));
            if(term.length && (kind==ClipKind::Text || kind==ClipKind::RichText)){
                const char *data=(const char*)sqlite3_column_text(q.s,0);
                const int len=sqlite3_column_bytes(q.s,0);
                if(simple && std::all_of(data,data+len,[](unsigned char c){return c>0 && c<128;})){
                    if(!strcasestr(data,ascii))continue;
                }else {
                    @autoreleasepool {
                        NSString *value=[[NSString alloc]initWithBytes:data length:len encoding:NSUTF8StringEncoding];
                        if(![value localizedCaseInsensitiveContainsString:term])continue;
                    }
                }
            }
            auto &e=out.emplace_back();e.content=q.text(0);e.kind=kind;
            e.image_width=sqlite3_column_int(q.s,1);e.image_height=sqlite3_column_int(q.s,2);
            e.created_at=std::chrono::system_clock::time_point(std::chrono::microseconds((int64_t)(sqlite3_column_double(q.s,3)*1e6)));
            e.pinned=sqlite3_column_int(q.s,4);
        }
        std::unordered_map<std::string_view,ClipboardEntry*> lookup;
        for(auto &e:out)lookup.emplace(e.content,&e);
        Query heights(db,"SELECT k,points FROM clip_heights");
        while(heights.step()){
            auto it=lookup.find(heights.text(0));
            if(it!=lookup.end())it->second->previewHeight=sqlite3_column_int(heights.s,1);
        }
        Query grids(db,"SELECT k,grid_w,grid_cols FROM clip_grid");
        while(grids.step()){
            auto it=lookup.find(grids.text(0));
            if(it!=lookup.end()){it->second->gridWidth=sqlite3_column_int(grids.s,1);it->second->gridColumns=sqlite3_column_int(grids.s,2);}
        }
        return out;
    }
    std::vector<ClipboardEntry> all() const override {
        Query q(db,"SELECT k,html,w,h,tm,pin,kind,COALESCE(points,64),grid_w,grid_cols FROM clips LEFT JOIN clip_heights USING(k) LEFT JOIN clip_grid USING(k) ORDER BY tm DESC");
        std::vector<ClipboardEntry> out;
        while(q.step()){
            auto &e=out.emplace_back();
            e.content=q.text(0);e.html=q.text(1);
            e.image_width=sqlite3_column_int(q.s,2);e.image_height=sqlite3_column_int(q.s,3);
            e.created_at=std::chrono::system_clock::time_point(std::chrono::microseconds((int64_t)(sqlite3_column_double(q.s,4)*1e6)));
            e.pinned=sqlite3_column_int(q.s,5);e.kind=ClipKind(sqlite3_column_int(q.s,6));
            e.previewHeight=sqlite3_column_int(q.s,7);
            e.gridWidth=sqlite3_column_int(q.s,8);e.gridColumns=sqlite3_column_int(q.s,9);
        }
        return out;
    }
    std::vector<std::byte> image(const std::string &key) const override {
        Query q(db,"SELECT img FROM clips WHERE k=?");q.bind(1,key);
        if(!q.step())return {};
        auto p=(const std::byte*)sqlite3_column_blob(q.s,0);
        if(!p)return {};
        return {p,p+sqlite3_column_bytes(q.s,0)};
    }
};
