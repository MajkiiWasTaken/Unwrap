#[path = "../crawler/mod.rs"]
mod crawler;
#[path = "../public_network.rs"]
mod public_network;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error + Send + Sync>> {
    crawler::run().await
}
