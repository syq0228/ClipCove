#include "core/HistoryService.hpp"
#include "core/SystemClock.hpp"
#include <sqlite3.h>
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
    }
    NSString *sourcePath(const std::string &key){
        Query q(db,"SELECT path FROM image_sources WHERE k=?");q.bind(1,key);
        if(!q.step())return nil;
        return [NSString stringWithUTF8String:q.text(0).c_str()];
    }
    void setSource(const std::string &key,NSString *path){
        if(!path.length){
            Query q(db,"DELETE FROM image_sources WHERE k=?");q.bind(1,key);q.step();return;
        }
        Query q(db,"INSERT OR REPLACE INTO image_sources SELECT k,? FROM clips WHERE k=? AND kind=?");
        q.bind(1,path.UTF8String);q.bind(2,key);sqlite3_bind_int(q.s,3,int(ClipKind::Image));q.step();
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
